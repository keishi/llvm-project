// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple x86_64-linux-gnu -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-mode=increment -falloc-token-max=1 -falloc-token-emit-debug-info -emit-llvm %s -o - | FileCheck %s --check-prefix=IR -DMODE=increment
// RUN: %clang_cc1 -triple x86_64-linux-gnu -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-mode=random -falloc-token-max=1 -falloc-token-emit-debug-info -emit-llvm %s -o - | FileCheck %s --check-prefix=IR -DMODE=random
// RUN: %clang_cc1 -triple x86_64-linux-gnu -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-mode=increment -falloc-token-max=1 -falloc-token-emit-debug-info -emit-obj %s -o %t.o
// RUN: llvm-dwarfdump --verify %t.o
// RUN: llvm-dwarfdump --debug-info %t.o | FileCheck %s --check-prefix=DWARF -DMODE=increment --implicit-check-not=DW_TAG_constant
// RUN: %clang_cc1 -triple x86_64-linux-gnu -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-mode=random -falloc-token-max=1 -falloc-token-emit-debug-info -emit-obj %s -o %t.o
// RUN: llvm-dwarfdump --verify %t.o
// RUN: llvm-dwarfdump --debug-info %t.o | FileCheck %s --check-prefix=DWARF -DMODE=random --implicit-check-not=DW_TAG_constant
// A one-token space forces collisions; both source locations and allocated_type
// references must survive.
// IR: @__alloc_token_malloc(i64 {{[^,]+}}, i64 0){{.*}}!dbg ![[FIRST:[0-9]+]]
// IR: @__alloc_token_malloc(i64 {{[^,]+}}, i64 0){{.*}}!dbg ![[SECOND:[0-9]+]]
// IR: !llvm.dbg.alloc_token.enabled = !{![[ENABLED:[0-9]+]]}
// IR: !llvm.dbg.alloc_token.records = !{![[A:[0-9]+]], ![[B:[0-9]+]]}
// IR-DAG: ![[ENABLED]] = !{![[CU:[0-9]+]]}
// IR-DAG: ![[A]] = !{![[CU]], i64 0, !"[[MODE]]", i64 1, !"int", !"", ![[FIRST]], ![[INTTY:[0-9]+]]}
// IR-DAG: ![[B]] = !{![[CU]], i64 0, !"[[MODE]]", i64 1, !"int", !"", ![[SECOND]], ![[INTTY]]}
// IR-DAG: ![[INTTY]] = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)
// DWARF: {{^0x[0-9a-f]+:   }}DW_TAG_constant
// DWARF: DW_AT_const_value (0)
// DWARF: DW_AT_name ("mode")
// DWARF-NEXT: DW_AT_const_value ("[[MODE]]")
// DWARF: DW_AT_name ("max_tokens")
// DWARF-NEXT: DW_AT_const_value (1)
// DWARF: DW_AT_name ("allocated_type")
// DWARF-NEXT: DW_AT_type ({{.*}}"int")
// DWARF: DW_AT_name ("alloc_token_location")
// DWARF-NEXT: DW_AT_decl_file ("sites.cc")
// DWARF-NEXT: DW_AT_decl_line (10)
// DWARF: {{^0x[0-9a-f]+:   }}DW_TAG_constant
// DWARF: DW_AT_const_value (0)
// DWARF: DW_AT_name ("mode")
// DWARF-NEXT: DW_AT_const_value ("[[MODE]]")
// DWARF: DW_AT_name ("max_tokens")
// DWARF-NEXT: DW_AT_const_value (1)
// DWARF: DW_AT_name ("allocated_type")
// DWARF-NEXT: DW_AT_type ({{.*}}"int")
// DWARF: DW_AT_name ("alloc_token_location")
// DWARF-NEXT: DW_AT_decl_file ("sites.cc")
// DWARF-NEXT: DW_AT_decl_line (11)

extern "C" void *malloc(decltype(sizeof(0))) __attribute__((malloc));
#line 10 "sites.cc"
int *first() { return static_cast<int *>(malloc(sizeof(int))); }
int *second() { return static_cast<int *>(malloc(sizeof(int))); }
