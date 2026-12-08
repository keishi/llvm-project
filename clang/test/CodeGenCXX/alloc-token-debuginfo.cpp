// RUN: %clang_cc1 -O2 -DOPTIMIZED -triple x86_64-linux-gnu -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-emit-debug-info -falloc-token-max=2 -emit-llvm %s -o - | FileCheck %s
// RUN: %clang_cc1 -triple x86_64-linux-gnu -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-emit-debug-info -falloc-token-max=2 -emit-llvm %s -o - | FileCheck %s
// RUN: %clang_cc1 -triple i386-linux-gnu -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-emit-debug-info -falloc-token-max=2 -emit-llvm %s -o - | FileCheck %s
// RUN: %clang_cc1 -triple x86_64-linux-gnu -debug-info-kind=limited -falloc-token-emit-debug-info -emit-llvm %s -o - | FileCheck %s --check-prefix=NO-SAN
// RUN: %clang_cc1 -triple x86_64-linux-gnu -debug-info-kind=limited -fsanitize=alloc-token -emit-llvm %s -o - | FileCheck %s --check-prefix=DISABLED
// RUN: %clang_cc1 -triple x86_64-linux-gnu -debug-info-kind=line-tables-only -fsanitize=alloc-token -falloc-token-emit-debug-info -emit-llvm %s -o - | FileCheck %s --check-prefix=DISABLED
// RUN: %clang_cc1 -triple x86_64-pc-windows-msvc -gcodeview -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-emit-debug-info -emit-llvm %s -o - | FileCheck %s --check-prefix=DISABLED

struct NoPtr { int value; };
using NoPtrAlias = NoPtr;
struct WithPtr { int *pointer; };
struct GlobalOnly { int value; };
struct OptimizedAway { int value; };
#ifdef OPTIMIZED
void removed() { delete new OptimizedAway; }
#endif
struct StackOnly { int value; };
GlobalOnly global;
int stack(int value) {
  StackOnly local{value};
  asm volatile("" : : "r"(&local) : "memory");
  return local.value;
}
NoPtr *first() { return new NoPtr; }
NoPtr *second() { return new NoPtrAlias; }
const NoPtr *third_const() { return new const NoPtr{}; }
WithPtr *fourth() { return new WithPtr; }

// Repeated allocations (including via typedef alias) share a type mapping.
// Const-qualified allocation keeps canonical type name while pointing to the
// unqualified struct DIE (carrying DW_AT_byte_size).
// Stack/global-only and optimized-away types do not contribute mappings.
// CHECK-NOT: !dbg.alloc_token.type
// CHECK: !llvm.dbg.alloc_token.records = !{![[NOPTR:[0-9]+]], ![[CONST_NOPTR:[0-9]+]], ![[PTR:[0-9]+]]}
// CHECK-DAG: ![[NOPTR]] = !{![[CU:[0-9]+]], i64 0, !"typehashpointersplit", i64 2, !"NoPtr", !"", null, ![[TYPE1:[0-9]+]]}
// CHECK-DAG: ![[CONST_NOPTR]] = !{![[CU]], i64 0, !"typehashpointersplit", i64 2, !"const NoPtr", !"", null, ![[TYPE1]]}
// CHECK-DAG: ![[PTR]] = !{![[CU]], i64 1, !"typehashpointersplit", i64 2, !"WithPtr", !"", null, ![[TYPE2:[0-9]+]]}
// CHECK-DAG: ![[TYPE1]] = distinct !DICompositeType(tag: DW_TAG_structure_type, name: "NoPtr"
// CHECK-DAG: ![[TYPE2]] = distinct !DICompositeType(tag: DW_TAG_structure_type, name: "WithPtr"
// CHECK-DAG: !DICompositeType(tag: DW_TAG_structure_type, name: "GlobalOnly"
// CHECK-DAG: !DICompositeType(tag: DW_TAG_structure_type, name: "StackOnly"
// NO-SAN-NOT: !dbg.alloc_token.type
// NO-SAN-NOT: llvm.dbg.alloc_token.records
// DISABLED-NOT: !dbg.alloc_token.type
// DISABLED-NOT: llvm.dbg.alloc_token
