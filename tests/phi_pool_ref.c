/* phi_pool_ref.c — runs water_glyphs2/phi_pool_kuramoto.c's own functions
 * (included unchanged) for one settle block + one update block, no files, no
 * sleep, and prints the readout the asm port is compared against.
 * build: gcc -O2 -o phi_pool_ref tests/phi_pool_ref.c -lm   (single thread)
 * run:   phi_pool_ref GENOME_HEX TICK_HEX SETTLE UPDATE                    */
#define main phi_pool_original_main
#include "../phyllotaxis/basin/phi_pool_kuramoto.c"
#undef main
int main(int argc,char**argv){
    uint32_t g=argc>1?(uint32_t)strtoul(argv[1],0,16):0x5625BA88u;
    uint32_t tick=argc>2?(uint32_t)strtoul(argv[2],0,16):0;
    int S=argc>3?atoi(argv[3]):200, U=argc>4?atoi(argv[4]):200;
    init_phi_constants(); if(alloc_lattice())return 1; init_bz_radii();
    precompute_shells();
    amp[IDX3(CX,CY,CZ)]=0.1;
    theta[IDX3(CX,CY,CZ)]=omega_phi((double)(g&0xFFFF))*2.0*M_PI;
    build_drive_map(g,tick);
    double ds[N_DSLOTS]; memset(ds,0,sizeof ds); uint64_t step=0;
    for(int s=0;s<S;s++){ step_wave(sin(2.0*M_PI*s/(S/4.0))*0.08+0.04); step++; }
    extract_dslots(ds); update_kuramoto(ds,tick);
    printf("settle: state=%s R=%.4f bases=%d%d%d%d spin=%.5f\n",lock_name(lock_state),kur_R,
        kur_bases[0],kur_bases[1],kur_bases[2],kur_bases[3],(double)t_spin_max);
    build_drive_map(g,tick);
    for(int s=0;s<U;s++){ step_wave(0.06+0.02*sin(2.0*M_PI*(double)step/512.0)); step++; }
    extract_dslots(ds);
    double mx=1e-10; for(int i=0;i<N_DSLOTS;i++) if(ds[i]>mx) mx=ds[i];
    double sc=2.0/mx; uint32_t bits=0;
    for(int i=0;i<N_DSLOTS;i++){ ds[i]*=sc; if(ds[i]>SQRT_PHI) bits|=1u<<i; }
    update_kuramoto(ds,tick);
    uint32_t sp2=0; for(int j=0;j<N_FUND;j++) sp2|=(uint32_t)kur_bases[j]<<(2*j);
    printf("update: state=%s R=%.4f bases=%d%d%d%d spin=%.5f d_bits=0x%08X\n",lock_name(lock_state),kur_R,
        kur_bases[0],kur_bases[1],kur_bases[2],kur_bases[3],(double)t_spin_max,bits);
    printf("dslots:"); for(int i=0;i<N_DSLOTS;i++) printf(" %.3f",ds[i]); printf("\n");
    printf("drive_shell=%zu dslot_shell=%zu amp_center=%.6f fwdmax=%.4f\n",n_drive,n_dslot,amp[IDX3(CX,CY,CZ)],(double)t_fwd_max);
    return 0;
}
