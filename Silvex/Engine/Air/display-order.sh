#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Delay the display queue and see whether the render queue can reuse a live plane.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
sed -n '/^    if (pipeline && ((src && present_src == src)/,/^    }$/p' "$1" > "$tmp/handoff.h"
grep -q 'waitForEvent:mtl4_disp_ev' "$tmp/handoff.h"
cat > "$tmp/order.m" <<'OBJC'
#import <Metal/Metal.h>
#include <assert.h>

static void check(id<MTLDevice> device, BOOL direct, BOOL overlay, BOOL pipeline)
{
    id<MTL4CommandQueue> q4 = [device newMTL4CommandQueue];
    id<MTL4CommandQueue> display = [device newMTL4CommandQueue];
    id<MTLSharedEvent> ready = [device newSharedEvent], gate = [device newSharedEvent];
    id<MTLSharedEvent> mtl4_disp_ev = [device newSharedEvent], reused = [device newSharedEvent];
    assert(q4 && display && ready && gate && mtl4_disp_ev && reused);
    [q4 signalEvent:ready value:1];
    [display waitForEvent:ready value:1];
    [display waitForEvent:gate value:1];
    [display signalEvent:mtl4_disp_ev value:1];

    // Only identity matters for the two planes. The queues and events are real.
    id src = ready, present_src = direct ? ready : gate;
    struct { BOOL overlay; } args = { overlay }, *a = &args;
    BOOL overlay_pipeline = YES;
    uint64_t disp_done = 1, mtl4_disp_done_val = disp_done;
    #include "handoff.h"
    [q4 signalEvent:reused value:1];
    assert([ready waitUntilSignaledValue:1 timeoutMS:2000]);
    BOOL live = pipeline && (direct || overlay);
    assert((mtl4_disp_done_val == 0) == live);
    BOOL early = [reused waitUntilSignaledValue:1 timeoutMS:live ? 40 : 2000];
    gate.signaledValue = 1;
    assert([mtl4_disp_ev waitUntilSignaledValue:1 timeoutMS:2000]);
    assert([reused waitUntilSignaledValue:1 timeoutMS:2000]);
    assert(early == !live);
}

int main(void) {
    @autoreleasepool {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        for (int i = 0; i < 8; i++) check(device, !!(i & 1), !!(i & 2), !!(i & 4));
        puts("Metal 4 display queue ordering passed");
    }
}
OBJC
/usr/bin/clang -arch arm64 -mmacosx-version-min=26.0 -fobjc-arc -Wall -Werror \
    "$tmp/order.m" -framework Foundation -framework Metal -o "$tmp/order"
"$tmp/order"
