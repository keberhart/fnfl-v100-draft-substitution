// fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
// In this fork line this file was authored or modified by an AI coding agent under human
// direction. Upstream authorship and the MIT license still cover everything not written
// here; measurements in results/ are single-box and self-reported. Not a warranty.
#define _GNU_SOURCE
#include <stdio.h>
#include <pthread.h>
#include <sched.h>
static void *w(void *a){
    pthread_t self = pthread_self();
    cpu_set_t set; CPU_ZERO(&set); CPU_SET(1,&set);            // engine-style: pin to CPU 1 (node 0)
    int rc = pthread_setaffinity_np(self,sizeof(set),&set);    // cache_util.cpp ignores this rc
    cpu_set_t got; CPU_ZERO(&got);
    pthread_getaffinity_np(self,sizeof(got),&got);
    unsigned long long mask=0; for(int c=0;c<64;c++) mask |= CPU_ISSET(c,&got)?1ULL<<c:0;
    printf("pin rc=%d; resulting mask=%llx\n", rc, mask);
    return 0;
}
int main(){ pthread_t t; pthread_create(&t,0,w,0); void*r; pthread_join(t,&r); return 0; }
