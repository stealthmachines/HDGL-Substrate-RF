/* delta_ref.c — ZCHG-hole's hdgl_delta / hdgl_atoms / hdgl_phimix (C, as in
 * the repo) against layer8_rf_modem/hdgl_delta.asm: same session key, same
 * atom per symbol, same ΔΩ packet bytes, and the asm decoder gives the block
 * back. Exit 0 = identical over all cases.                                  */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include "hdgl_delta.h"
extern uint8_t zh_key[32]; extern uint8_t zd_pkt[]; extern uint8_t zd_out[256];
extern const uint8_t *zd_dict; extern uint64_t zd_dict_len;
void t_session(const void*, uint64_t, uint64_t); uint64_t t_atom(uint64_t);
int t_encode(uint64_t, const uint8_t*); int t_decode(uint64_t, const uint8_t*, int);
static uint64_t rng = 0x9E3779B97F4A7C15ull;
static uint32_t rnd(void){ rng ^= rng << 13; rng ^= rng >> 7; rng ^= rng << 17; return (uint32_t)rng; }
int main(void){
  static uint8_t dict[16*256];
  for(int i=0;i<16;i++){ char line[256]; memset(dict+i*256,'.',256);
    int n=snprintf(line,sizeof line,"zchg:// rung S%d f=%d Hz host=phi4096-84cd0691 slot=%d ;",i%7,(int)(187.5*(1<<(i%7))),i);
    memcpy(dict+i*256,line,(size_t)n); }
  hdgl_dict_t D={dict,sizeof dict}; zd_dict=dict; zd_dict_len=sizeof dict;
  const char sec[]="rf-loopback"; uint64_t nonce=0x5625BA88;
  hdgl_atom_session_t S; hdgl_atom_session_init(&S,sec,strlen(sec),nonce);
  t_session(sec,strlen(sec),nonce);
  if(memcmp(S.key,zh_key,32)){ puts("session key differs"); return 1; }
  hdgl_atom_lib_t L; hdgl_atom_lib_init(&L);
  int kinds[4]={0}, bad=0;
  for(uint64_t sym=0; sym<400; sym++){
    uint8_t plain[256], cpkt[300]; size_t catom=0;
    uint32_t r=rnd()%4; memcpy(plain, dict+(rnd()%16)*256, 256);
    if(r==1){ int lo=rnd()%200, len=1+rnd()%40; for(int i=lo;i<lo+len&&i<256;i++) plain[i]^=(uint8_t)(1+rnd()%255); }
    if(r==2){ for(int j=0;j<6;j++) plain[rnd()%256]^=(uint8_t)(1+rnd()%255); }
    if(r==3){ for(int i=0;i<256;i++) plain[i]=(uint8_t)rnd(); }
    size_t cl=hdgl_delta_encode(&S,&L,&D,sym,plain,cpkt,sizeof cpkt,&catom);
    int al=t_encode(sym,plain);
    if((size_t)al!=cl || memcmp(cpkt,zd_pkt,cl)){ printf("sym %llu: packet differs (C %zu bytes flag %d, asm %d bytes flag %d)\n",(unsigned long long)sym,cl,cpkt[0],al,zd_pkt[0]); bad=1; break; }
    if(t_atom(sym)!=catom){ printf("sym %llu: atom differs\n",(unsigned long long)sym); bad=1; break; }
    if(t_decode(sym,zd_pkt,al)||memcmp(zd_out,plain,256)){ printf("sym %llu: asm decode differs\n",(unsigned long long)sym); bad=1; break; }
    kinds[cpkt[0]]++;
  }
  if(bad) return 1;
  printf("hdgl_delta.asm = ZCHG-hole C over 400 blocks: EXACT %d, SPARSE %d, RAW %d, RUN %d; keys, atoms, packets identical; asm decode exact\n",kinds[0],kinds[1],kinds[2],kinds[3]);
  return 0;
}
