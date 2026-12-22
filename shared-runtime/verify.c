#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

#define GST "./GStreamer.framework/Versions/1.0/lib/"

static void *load(const char *file, const char *symbol) {
    void *lib = dlopen(file, RTLD_NOW | RTLD_LOCAL);
    void *entry = lib ? dlsym(lib, symbol) : NULL;
    if (!entry) {
        fprintf(stderr, "%s: %s\n", file, dlerror());
        exit(1);
    }
    return entry;
}

int main(void) {
    load("./libinotify.0.dylib", "inotify_init");
    load("./libSDL2-2.0.0.dylib", "SDL_Init");
    load("./libfreetype.6.dylib", "FT_Init_FreeType");
    int (*init)(void) = load("./libgnutls.30.dylib", "gnutls_global_init");
    if (init() < 0) return 1;
    load(GST "libavcodec.61.dylib", "avcodec_version");
    load(GST "libavformat.61.dylib", "avformat_version");
    load("./libavcodec.63.dylib", "avcodec_version");
    load("./libavformat.63.dylib", "avformat_version");
    load(GST "libgstvideo-1.0.0.dylib", "gst_video_info_init");
    load(GST "libgstaudio-1.0.0.dylib", "gst_audio_info_init");
    return 0;
}
