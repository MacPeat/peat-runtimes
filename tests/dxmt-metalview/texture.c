/* Offscreen probe for Peat's two DXMT engines. Build both architectures and run
 * as texture.exe and as steep.exe. No game files or existing prefix required. */
#define COBJMACROS
#include <windows.h>
#include <d3d11_1.h>
#include <d3dcompiler.h>
#include <stdio.h>
#include <string.h>

#define CHECK(call) do { HRESULT hr = (call); if (FAILED(hr)) { \
    fprintf(stderr, "%s failed (0x%08lx)\n", #call, (unsigned long)hr); return 1; \
} } while (0)

int main(int argc, char **argv) {
    (void)argc;
    int steep = !stricmp(argv[0], "steep.exe");
    const char *name = strrchr(argv[0], '\\');
    if (name) steep = !stricmp(name + 1, "steep.exe");

    ID3D11Device *dev;
    ID3D11DeviceContext *ctx;
    CHECK(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0,
                            D3D11_SDK_VERSION, &dev, NULL, &ctx));
    if (!GetModuleHandleA("winemetal.dll")) {
        fprintf(stderr, "Expected DXMT, missing winemetal.dll\n");
        return 1;
    }

    D3D11_TEXTURE2D_DESC desc = {0};
    desc.Width = desc.Height = 64;
    desc.ArraySize = desc.MipLevels = desc.SampleDesc.Count = 1;
    desc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    desc.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
    desc.MiscFlags = D3D11_RESOURCE_MISC_SHARED;
    ID3D11Texture2D *shared, *color, *staging;
    CHECK(ID3D11Device_CreateTexture2D(dev, &desc, NULL, &shared));
    IDXGISurface1 *surface;
    CHECK(ID3D11Texture2D_QueryInterface(shared, &IID_IDXGISurface1, (void **)&surface));
    DXGI_SURFACE_DESC size;
    CHECK(IDXGISurface1_GetDesc(surface, &size));
    if (size.Width != desc.Width || size.Height != desc.Height) return 1;
    IDXGISurface1_Release(surface);

    /* A regular program must still see failure for an unsupported sample count. */
    UINT levels = 0;
    CHECK(ID3D11Device_CheckMultisampleQualityLevels(dev, desc.Format, 8, &levels));
    desc.MiscFlags = 0;
    desc.SampleDesc.Count = 8;
    HRESULT result = ID3D11Device_CreateTexture2D(dev, &desc, NULL, &color);
    if (!levels && !steep) {
        if (SUCCEEDED(result)) {
            fprintf(stderr, "The Steep override leaked to a different program\n");
            return 1;
        }
        desc.SampleDesc.Count = 4;
        CHECK(ID3D11Device_CreateTexture2D(dev, &desc, NULL, &color));
    } else {
        CHECK(result);
    }

    ID3D11RenderTargetView *target;
    CHECK(ID3D11Device_CreateRenderTargetView(dev, (ID3D11Resource *)color, NULL, &target));
    /* A clear alone doesn't exercise DXMT's LLVM shader translator. Draw a
     * fullscreen triangle and require the pixel shader to replace black. */
    const float clear[] = {0, 0, 0, 1};
    ID3D11DeviceContext_ClearRenderTargetView(ctx, target, clear);
    static const char hlsl[] =
        "float4 vs(uint id : SV_VertexID) : SV_Position {"
        "  float2 uv = float2((id << 1) & 2, id & 2);"
        "  return float4(uv * float2(2, -2) + float2(-1, 1), 0, 1);"
        "}"
        "float4 ps() : SV_Target { return float4(1, 0, 1, 1); }";
    ID3DBlob *code;
    ID3D11VertexShader *vs;
    ID3D11PixelShader *ps;
    CHECK(D3DCompile(hlsl, sizeof(hlsl) - 1, NULL, NULL, NULL, "vs", "vs_5_0", 0, 0, &code, NULL));
    CHECK(ID3D11Device_CreateVertexShader(dev, ID3D10Blob_GetBufferPointer(code),
                                          ID3D10Blob_GetBufferSize(code), NULL, &vs));
    ID3D10Blob_Release(code);
    CHECK(D3DCompile(hlsl, sizeof(hlsl) - 1, NULL, NULL, NULL, "ps", "ps_5_0", 0, 0, &code, NULL));
    CHECK(ID3D11Device_CreatePixelShader(dev, ID3D10Blob_GetBufferPointer(code),
                                         ID3D10Blob_GetBufferSize(code), NULL, &ps));
    ID3D10Blob_Release(code);
    D3D11_VIEWPORT viewport = {0, 0, (float)desc.Width, (float)desc.Height, 0, 1};
    ID3D11DeviceContext_RSSetViewports(ctx, 1, &viewport);
    ID3D11DeviceContext_OMSetRenderTargets(ctx, 1, &target, NULL);
    ID3D11DeviceContext_IASetPrimitiveTopology(ctx, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    ID3D11DeviceContext_VSSetShader(ctx, vs, NULL, 0);
    ID3D11DeviceContext_PSSetShader(ctx, ps, NULL, 0);
    ID3D11DeviceContext_Draw(ctx, 3, 0);
    ID3D11DeviceContext_ClearState(ctx);
    ID3D11PixelShader_Release(ps);
    ID3D11VertexShader_Release(vs);
    ID3D11DeviceContext_ResolveSubresource(ctx, (ID3D11Resource *)shared, 0,
                                          (ID3D11Resource *)color, 0, desc.Format);
    desc.SampleDesc.Count = 1;
    desc.BindFlags = 0;
    desc.Usage = D3D11_USAGE_STAGING;
    desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    CHECK(ID3D11Device_CreateTexture2D(dev, &desc, NULL, &staging));
    ID3D11DeviceContext_CopyResource(ctx, (ID3D11Resource *)staging, (ID3D11Resource *)shared);
    D3D11_MAPPED_SUBRESOURCE map;
    CHECK(ID3D11DeviceContext_Map(ctx, (ID3D11Resource *)staging, 0, D3D11_MAP_READ, 0, &map));
    DWORD pixel = *(const DWORD *)map.pData;
    ID3D11DeviceContext_Unmap(ctx, (ID3D11Resource *)staging, 0);
    printf("%u-bit %s, 8x levels=%u, resolved pixel=%08lx\n",
           (unsigned)(8 * sizeof(void *)), steep ? "Steep" : "normal", levels, pixel);
    ID3D11Texture2D_Release(staging);
    ID3D11RenderTargetView_Release(target);
    ID3D11Texture2D_Release(color);
    ID3D11Texture2D_Release(shared);
    ID3D11DeviceContext_Release(ctx);
    ID3D11Device_Release(dev);
    return pixel == 0xffff00ff ? 0 : 1;
}
