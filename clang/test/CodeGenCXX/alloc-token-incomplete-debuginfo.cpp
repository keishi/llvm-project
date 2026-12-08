// RUN: %clang_cc1 -triple x86_64-linux-gnu -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-emit-debug-info -falloc-token-max=2 -emit-llvm %s -o - | FileCheck %s
using size_t = decltype(sizeof(0));
extern "C" void *malloc(size_t) __attribute__((malloc));
struct Incomplete;
Incomplete *pointer;
struct Complete { int *pointer; };
Complete complete;
Complete *allocate() { return new Complete; }
Incomplete *allocate_incomplete(size_t n) {
  return static_cast<Incomplete *>(malloc(n));
}
// CHECK-DAG: !DICompositeType(tag: DW_TAG_structure_type, name: "Incomplete"{{.*}}flags: DIFlagFwdDecl{{.*}})
// CHECK-DAG: !llvm.dbg.alloc_token.records = !{![[RECORD:[0-9]+]], ![[FALLBACK:[0-9]+]]}
// CHECK-DAG: ![[RECORD]] = !{![[CU:[0-9]+]], i64 1, !"typehashpointersplit", i64 2, !"Complete", !"", null, ![[TYPE:[0-9]+]]}
// CHECK-DAG: ![[FALLBACK]] = !{![[CU]], i64 0, !"typehashpointersplit", i64 2, !"", !"", !{{[0-9]+}}, null}
// CHECK-DAG: ![[TYPE]] = distinct !DICompositeType(tag: DW_TAG_structure_type, name: "Complete"
