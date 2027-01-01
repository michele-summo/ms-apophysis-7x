/* Which of the objects of fine.c this processor can run: 0 none, 1 SSE4.1, 2 AVX2 and FMA. See fine.c */
static void ask(unsigned a, unsigned c, unsigned *r) { __asm__("cpuid" : "=a"(r[0]), "=b"(r[1]), "=c"(r[2]), "=d"(r[3]) : "0"(a), "2"(c)); }
int fine_level(void) {
  unsigned r[4], most, low, high;
  ask(0, 0, r); most = r[0];
  ask(1, 0, r);
  if (!(r[2] & 1u << 19)) return 0;
  if (most < 7 || !(r[2] & 1u << 12) || !(r[2] & 1u << 27)) return 1;      // FMA, and the system keeps the registers
  __asm__("xgetbv" : "=a"(low), "=d"(high) : "c"(0));
  if ((low & 6) != 6) return 1;
  ask(7, 0, r);
  return r[1] & 1u << 5 ? 2 : 1;
}
