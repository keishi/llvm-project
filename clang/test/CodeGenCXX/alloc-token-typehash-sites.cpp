// RUN: %clang_cc1 -triple x86_64-linux-gnu -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-mode=typehash -falloc-token-max=1 -falloc-token-emit-debug-info -emit-llvm %s -o - | FileCheck %s -DMODE=typehash
// RUN: %clang_cc1 -triple x86_64-linux-gnu -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-mode=typehashpointersplit -falloc-token-max=1 -falloc-token-emit-debug-info -emit-llvm %s -o - | FileCheck %s -DMODE=typehashpointersplit
// RUN: %clang_cc1 -triple x86_64-linux-gnu -debug-info-kind=limited -falloc-token-mode=typefunchash -falloc-token-max=1 -falloc-token-emit-debug-info -emit-llvm %s -o - | FileCheck %s --check-prefix=BUILTIN
// Both record types and builtin types produce deduplicated type records with
// allocated_type references in TypeHash modes, while failed inference retains
// its source location. Standalone __builtin_infer_alloc_token also records
// without -fsanitize=alloc-token.
using size_t = decltype(sizeof(0));
extern "C" void *malloc(size_t) __attribute__((malloc));
struct Known { int value; };
Known *record() { return new Known; }
int *scalar1() { return new int; }
int *scalar2() { return new int; }
void *unknown(size_t n) { return malloc(n); }
size_t intrinsic_only() { return __builtin_infer_alloc_token(sizeof(Known)); }
// CHECK: @__alloc_token__Znwm(i64 {{[^,]+}}, i64 0)
// CHECK: @__alloc_token__Znwm(i64 {{[^,]+}}, i64 0)
// CHECK: @__alloc_token__Znwm(i64 {{[^,]+}}, i64 0)
// CHECK: @__alloc_token_malloc(i64 {{[^,]+}}, i64 0){{.*}}!dbg ![[UNKNOWN:[0-9]+]]
// CHECK: !llvm.dbg.alloc_token.records = !{![[TYPE:[0-9]+]], ![[INT:[0-9]+]], ![[FALLBACK:[0-9]+]]}
// CHECK-DAG: ![[TYPE]] = !{![[CU:[0-9]+]], i64 0, !"[[MODE]]", i64 1, !"Known", !"", null, ![[KNOWN:[0-9]+]]}
// CHECK-DAG: ![[KNOWN]] = distinct !DICompositeType(tag: DW_TAG_structure_type, name: "Known"
// CHECK-DAG: ![[INT]] = !{![[CU]], i64 0, !"[[MODE]]", i64 1, !"int", !"", null, ![[INTTY:[0-9]+]]}
// CHECK-DAG: ![[INTTY]] = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)
// CHECK-DAG: ![[FALLBACK]] = !{![[CU]], i64 0, !"[[MODE]]", i64 1, !"", !"", ![[UNKNOWN]], null}
// BUILTIN: !llvm.dbg.alloc_token.records = !{![[BREC:[0-9]+]]}
// BUILTIN: ![[BREC]] = !{!{{[0-9]+}}, i64 0, !"typefunchash", i64 1, !"Known", !"intrinsic_only", !{{[0-9]+}}, ![[BKNOWN:[0-9]+]]}
// BUILTIN-DAG: ![[BKNOWN]] = distinct !DICompositeType(tag: DW_TAG_structure_type, name: "Known"
