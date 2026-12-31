#include <stdint.h>
#include <stdio.h>

/* Force the 128-by-64 path. Both signed limits are valid quotients. */
static int check(uint64_t high, uint64_t low, int64_t divisor, int64_t expected)
{
    __asm__ volatile ("idivq %2" : "+a"(low), "+d"(high) : "r"(divisor) : "cc");
    return (int64_t)low == expected && high == 0;
}

int main(void)
{
    if (!check(0, UINT64_MAX - 1, 2, INT64_MAX)) return 1;
    if (!check(1, 0, -2, INT64_MIN)) return 2;
    puts("PASS long IDIV signed limits");
    return 0;
}
