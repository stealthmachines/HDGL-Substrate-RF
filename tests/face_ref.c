/* face_ref.c — runs face_operator.c (the spec, symbols renamed c_*) and
 * face_operator.asm side by side over the same scripted dialect, and checks
 * that every tick leaves the same lock, tick, genome, lattice and checkpoint
 * ring. Exit 0 = identical.                                                  */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#define face_phi_hash c_face_phi_hash
#define face_realize c_face_realize
#define face_genome c_face_genome
#define face_settle c_face_settle
#define face_checkpoint c_face_checkpoint
#define face_tick c_face_tick
#define face_tick_steps c_face_tick_steps
#define face_tick_observe c_face_tick_observe
#define face_key c_face_key
#define face_mouse c_face_mouse
#include "face_operator_ref.c"
#undef face_phi_hash
#undef face_realize
#undef face_genome
#undef face_settle
#undef face_checkpoint
#undef face_tick
#undef face_key
/* asm side */
extern void face_realize(void*), face_tick(void*), face_key(void*, int);
extern uint64_t face_phi_hash(const char*);
enum { FN_NAME=0, FN_ID=8, FN_STATE=16, FN_ACTIVE=20, FN_COLS=24, FN_ROWS=28, FN_SELF=32,
       FN_INIT=40, FN_STEP=48, FN_OBSERVE=56, FN_INPUT=64, FN_COORD=72, FN_LOCK=80,
       FN_CPCOUNT=84, FN_TICK=88, FN_GENOME=96, FN_LATTICE=112, FN_CP=624, FN_SURFACE=752, FN_SIZE=1760 };
/* scripted dialect: a 40x25 text screen that changes in bursts, then holds */
struct TD { unsigned long n; unsigned char scr[1000]; int inits; };
static void td_init(void*s){ struct TD*t=s; t->n=0; memset(t->scr,' ',1000); t->inits++; }
static int td_step(void*s,unsigned q){ struct TD*t=s; (void)q; t->n++;
  if((t->n/7)%3!=2){ int row=(int)(t->n%25); char b[41]; snprintf(b,41,"READY. %lu %08lx",t->n,t->n*2654435761ul);
    memcpy(t->scr+row*40,b,strlen(b)); } return 0; }
static void td_obs(void*s,unsigned char*surf,int c,int r){ struct TD*t=s; memcpy(surf,t->scr,(size_t)(c*r)); }
static void td_in(void*s,uint8_t k){ struct TD*t=s; t->scr[999]=k; }
#ifndef NT
#define NT 3000
#endif
/* the face operator uses K_64 as the OS grows it (gate8a): grown here too */
extern int ph_emerge(void);
void sub_puts(void){}
int main(void){
  ph_emerge();
  static struct TD ta, tb; static struct FaceNode cf; static unsigned char af[FN_SIZE];
  cf.name="c64"; cf.self=&ta; cf.basis.init=td_init; cf.basis.step=td_step; cf.basis.observe=td_obs; cf.basis.input=td_in;
  *(const char**)(af+FN_NAME)="c64"; *(void**)(af+FN_SELF)=&tb;
  *(void**)(af+FN_INIT)=(void*)td_init; *(void**)(af+FN_STEP)=(void*)td_step;
  *(void**)(af+FN_OBSERVE)=(void*)td_obs; *(void**)(af+FN_INPUT)=(void*)td_in;
  if(c_face_phi_hash("alpine")!=face_phi_hash("alpine")){ puts("hash differs"); return 1; }
  c_face_realize(&cf); face_realize(af);
  int bad=0, edges=0;
  for(int i=0;i<NT;i++){
    if(i%97==0){ c_face_key(&cf,'A'+i%26); face_key(af,'A'+i%26); }
    c_face_tick(&cf); face_tick(af);
    if(cf.id!=*(uint64_t*)(af+FN_ID)) bad|=1;
    if(cf.settle_lock!=*(int*)(af+FN_LOCK)) bad|=2;
    if(cf.lattice_tick!=*(uint64_t*)(af+FN_TICK)) bad|=4;
    if(memcmp(cf.genome,af+FN_GENOME,9)) bad|=8;
    if(memcmp(cf.lattice,af+FN_LATTICE,512)) bad|=16;
    if(cf.checkpoint_count!=*(uint32_t*)(af+FN_CPCOUNT)) bad|=32;
    if(memcmp(cf.checkpoints,af+FN_CP,128)) bad|=64;
    if(memcmp(cf.surface,af+FN_SURFACE,1000)) bad|=128;
    if((int)cf.state!=*(int*)(af+FN_STATE)) bad|=256;
    if(bad){ printf("tick %d differs (mask 0x%x)\n",i,bad); return 1; }
  }
  edges=(int)cf.checkpoint_count;
  printf("face_operator.asm = face_operator.c over %d ticks: lock edges %d, genome %s, last combined %016llx\n",
         NT, edges, cf.genome, (unsigned long long)cf.checkpoints[(edges-1)%4].shell_combined);
  return edges>0?0:2;
}
