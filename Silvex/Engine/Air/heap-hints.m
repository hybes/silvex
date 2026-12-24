// Runs release_handle / alloc_private_texture as extracted from metal-bridge.sh (extracted.h) on the real GPU
// device.
#import <Metal/Metal.h>
#import <objc/runtime.h>
#include <os/lock.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
typedef uint64_t u64;
typedef uint32_t NTSTATUS;
#define OBJ(h) ((__bridge id)(void *)(uintptr_t)(h))
static u64 hand_out(id o) { return (u64)(uintptr_t)(__bridge_retained void *)o; }
static u64 now_ns(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW); }
static id<MTLDevice> device;
static NSMutableArray<id<MTLHeap>> *tex_heaps, *rt_heaps, *buf_heaps;
static os_unfair_lock tex_heap_lock = OS_UNFAIR_LOCK_INIT, buf_heap_lock = OS_UNFAIR_LOCK_INIT,
                      set_lock = OS_UNFAIR_LOCK_INIT;
static _Atomic long long mem_wrap, mem_buf, mem_tex, placed_heaps, placed_heap_bytes;
static NSMutableSet *live;
static int in_set, out_set;
static void make_resident(id<MTLAllocation> a)
{
    os_unfair_lock_lock(&set_lock);
    [live addObject:a];
    in_set++;
    os_unfair_lock_unlock(&set_lock);
}
static void unresident(id<MTLAllocation> a)
{
    os_unfair_lock_lock(&set_lock);
    [live removeObject:a];
    out_set++;
    os_unfair_lock_unlock(&set_lock);
}
static void say_memory(const char *w) { (void)w; }
static void shadowRelease(u64 h) { (void)h; }
static void conc_drop(u64 h) { (void)h; }
#include "extracted.h"
static u64 rng = 88172645463325252ull;
static u64 rnd(void)
{
    rng ^= rng << 13;
    rng ^= rng >> 7;
    rng ^= rng << 17;
    return rng;
}
static MTLTextureDescriptor *desc(int k)
{
    static const int dim[6] = {64, 128, 256, 512, 1024, 2048};
    MTLTextureDescriptor *d =
        [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBC7_RGBAUnorm
                                                           width:dim[k]
                                                          height:dim[k]
                                                       mipmapped:YES];
    d.storageMode = MTLStorageModePrivate;
    d.hazardTrackingMode = MTLHazardTrackingModeUntracked;
    d.usage = MTLTextureUsageShaderRead;
    return d;
}
static void rel(u64 h)
{
    struct release_args a = {h};
    release_handle(&a);
}
static u64 make(int k)
{
    @autoreleasepool {
        id t = alloc_private_texture(desc(k));
        if (!t) {
            puts("FAIL alloc");
            exit(1);
        }
        return hand_out(t);
    }
}
static long heap_index(u64 h)
{
    @autoreleasepool {
        return (long)[tex_heaps indexOfObjectIdenticalTo:((id<MTLTexture>)OBJ(h)).heap];
    }
}
static u64 view_of(u64 h)
{
    @autoreleasepool {
        return hand_out(
            [(id<MTLTexture>)OBJ(h) newTextureViewWithPixelFormat:MTLPixelFormatBC7_RGBAUnorm_sRGB]);
    }
}
static int cmp(const void *a, const void *b)
{
    u64 x = *(const u64 *)a, y = *(const u64 *)b;
    return x < y ? -1 : x > y;
}

static void counters(const char *what)
{
    printf("%s: wrap %lld buf %lld tex %lld placed %lld/%lld in %d out %d live %lu\n", what,
           atomic_load(&mem_wrap), atomic_load(&mem_buf), atomic_load(&mem_tex), atomic_load(&placed_heaps),
           atomic_load(&placed_heap_bytes), in_set, out_set, (unsigned long)live.count);
}
static void kinds(void)
{
    @autoreleasepool {
        MTLResourceOptions o = MTLResourceStorageModeShared | MTLResourceHazardTrackingModeUntracked;
        id<MTLBuffer> w = [device newBufferWithLength:65536 options:o];
        w.label = @"w";
        make_resident(w);
        atomic_fetch_add(&mem_wrap, 65536);
        id<MTLBuffer> b = [device newBufferWithLength:131072 options:o];
        make_resident(b);
        atomic_fetch_add(&mem_buf, 131072);
        id<MTLTexture> t = [device newTextureWithDescriptor:desc(2)];
        make_resident(t);
        atomic_fetch_add(&mem_tex, (long long)t.allocatedSize);
        id<MTLTexture> tv = [t newTextureViewWithPixelFormat:MTLPixelFormatBC7_RGBAUnorm_sRGB];
        MTLTextureDescriptor *bd =
            [MTLTextureDescriptor textureBufferDescriptorWithPixelFormat:MTLPixelFormatR32Uint
                                                                   width:256
                                                         resourceOptions:o
                                                                   usage:MTLTextureUsageShaderRead];
        id<MTLTexture> bv = [b newTextureWithDescriptor:bd offset:0 bytesPerRow:1024];
        MTLHeapDescriptor *hd = [MTLHeapDescriptor new];
        hd.size = 1 << 20;
        hd.storageMode = MTLStorageModeShared;
        hd.hazardTrackingMode = MTLHazardTrackingModeUntracked;
        hd.type = MTLHeapTypeAutomatic;
        id<MTLHeap> ha = [device newHeapWithDescriptor:hd];
        make_resident(ha);
        id<MTLBuffer> hb = [ha newBufferWithLength:65536 options:o];
        hd.type = MTLHeapTypePlacement;
        hd.storageMode = MTLStorageModePrivate;
        id<MTLHeap> hp = [device newHeapWithDescriptor:hd];
        make_resident(hp);
        atomic_fetch_add(&placed_heaps, 1);
        atomic_fetch_add(&placed_heap_bytes, (long long)hp.size);
        id<MTLTexture> pt = [hp newTextureWithDescriptor:desc(1) offset:0];
        MTLSamplerDescriptor *sd = [MTLSamplerDescriptor new];
        id s = [device newSamplerStateWithDescriptor:sd];
        id ds = [device newDepthStencilStateWithDescriptor:[MTLDepthStencilDescriptor new]];
        u64 h[] = {hand_out(bv), hand_out(tv), hand_out(hb), hand_out(pt), hand_out(s), hand_out(ds),
                   hand_out(t),  hand_out(b),  hand_out(w),  hand_out(ha), hand_out(hp)};
        const char *n[] = {"buffer view", "view",   "heap buffer", "placed texture", "sampler",       "depth",
                           "texture",     "buffer", "wrap",        "heap",           "placement heap"};
        for (int i = 0; i < 11; i++) {
            rel(h[i]);
            counters(n[i]);
        }
    }
}
#define LIVE 6000
static u64 tex[LIVE], vw[LIVE];
// Random churn; prints a hash of which heap (by position) every allocation landed in.
static void placement(void)
{
    u64 hash = 1469598103934665603ull;
    int peak = 0;
    memset(tex, 0, sizeof tex);
    memset(vw, 0, sizeof vw);
    for (int i = 0; i < 60000; i++) {
        int k = (int)(rnd() % LIVE);
        if (tex[k]) {
            // Half the time the view outlives its texture, so the view's release is what frees the room.
            if (vw[k] && (rnd() & 1)) {
                rel(tex[k]);
                rel(vw[k]);
            } else {
                if (vw[k])
                    rel(vw[k]);
                rel(tex[k]);
            }
            tex[k] = vw[k] = 0;
        } else {
            int z = (int)(rnd() % 100);
            tex[k] = make(z < 40 ? 1 : z < 70 ? 2 : z < 90 ? 3 : z < 98 ? 4 : 5);
            if (rnd() & 1)
                vw[k] = view_of(tex[k]);
            hash = (hash ^ (u64)heap_index(tex[k])) * 1099511628211ull;
            if ((int)tex_heaps.count > peak)
                peak = (int)tex_heaps.count;
        }
    }
    printf("placement hash %016llx peak heaps %d at end %lu\n", hash, peak, (unsigned long)tex_heaps.count);
    for (int k = 0; k < LIVE; k++) {
        if (vw[k])
            rel(vw[k]);
        if (tex[k])
            rel(tex[k]);
    }
    prune_empty_tex_heaps();
    printf("after release: heaps %lu\n", (unsigned long)tex_heaps.count);
}
static void *churn(void *arg)
{
    u64 s = (u64)(uintptr_t)arg * 7919 + 1, mine[200] = {0};
    for (int i = 0; i < 20000; i++) {
        s = s * 6364136223846793005ull + 1442695040888963407ull;
        int k = (int)((s >> 33) % 200);
        if (mine[k]) {
            rel(mine[k]);
            mine[k] = 0;
        } else
            mine[k] = make((int)((s >> 45) % 5));
    }
    for (int k = 0; k < 200; k++)
        if (mine[k])
            rel(mine[k]);
    return NULL;
}
static void bench(int heaps)
{
    // Fill `heaps` heaps, open small holes everywhere, then stream: release one texture, make one the size of
    // 1024².
    static u64 all[200000];
    int n = 0;
    while ((int)tex_heaps.count < heaps)
        all[n++] = make((int)(rnd() % 3) + 1);
    for (int i = 0; i < n; i += 4) {
        rel(all[i]);
        all[i] = 0;
    }
    enum { N = 4000 };
    static u64 ta[N], tr[N], tv[N];
    u64 got[8] = {0};
    for (int i = 0; i < N; i++) {
        int k;
        do
            k = (int)(rnd() % (u64)n);
        while (!all[k]);
        u64 v = view_of(all[k]);
        u64 t0 = now_ns();
        rel(v);
        u64 t1 = now_ns();
        rel(all[k]);
        u64 t2 = now_ns();
        tv[i] = t1 - t0;
        tr[i] = t2 - t1;
        if (got[i & 7])
            rel(got[i & 7]);
        @autoreleasepool {
            MTLTextureDescriptor *d = desc(4);
            u64 a = now_ns();
            id t = alloc_private_texture(d);
            ta[i] = now_ns() - a;
            got[i & 7] = hand_out(t);
        }
        all[k] = make(1);
    }
    qsort(ta, N, 8, cmp);
    qsort(tr, N, 8, cmp);
    qsort(tv, N, 8, cmp);
    printf(
        "%4d heaps: alloc p50 %6.2f p95 %6.2f us | texture release p50 %5.2f us | view release p50 %5.2f us\n",
        (int)tex_heaps.count, ta[N / 2] / 1e3, ta[N * 95 / 100] / 1e3, tr[N / 2] / 1e3, tv[N / 2] / 1e3);
    for (int i = 0; i < 8; i++)
        if (got[i])
            rel(got[i]);
    for (int i = 0; i < n; i++)
        if (all[i])
            rel(all[i]);
    prune_empty_tex_heaps();
}
int main(int argc, char **argv)
{
    @autoreleasepool {
        device = MTLCreateSystemDefaultDevice();
        live = [NSMutableSet new];
    }
    if (argc > 1 && !strcmp(argv[1], "bench")) {
        int h[] = {32, 128, 256};
        for (int i = 0; i < 3; i++)
            bench(h[i]);
        return 0;
    }
    if (argc > 1 && !strcmp(argv[1], "threads")) {
        pthread_t t[4];
        for (long i = 0; i < 4; i++)
            pthread_create(&t[i], NULL, churn, (void *)(i + 1));
        for (int i = 0; i < 4; i++)
            pthread_join(t[i], NULL);
        prune_empty_tex_heaps();
        printf("threads: heaps left %lu\n", (unsigned long)tex_heaps.count);
        return tex_heaps.count > 2;
    }
    kinds();
    placement();
    counters("end");
    return 0;
}
