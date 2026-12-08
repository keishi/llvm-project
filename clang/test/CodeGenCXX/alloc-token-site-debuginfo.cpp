// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple x86_64-linux-gnu -O2 -falloc-token-max=256 -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-mode=typefunchash -falloc-token-emit-debug-info -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple x86_64-linux-gnu -O2 -falloc-token-max=256 -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-mode=typefunchash -falloc-token-emit-debug-info -emit-obj %s -o %t.o
// RUN: llvm-dwarfdump --verify %t.o
// RUN: llvm-dwarfdump --debug-info %t.o | FileCheck %s --check-prefixes=DWARF,OBJECT --implicit-check-not=DW_TAG_constant
// RUN: %clang_cc1 -triple x86_64-linux-gnu -O2 -falloc-token-max=256 -debug-info-kind=limited -fsanitize=alloc-token -falloc-token-mode=typefunchash -emit-llvm %s -o - | FileCheck %s --check-prefix=DISABLED
// RUN: %clang_cc1 -triple x86_64-linux-gnu -O2 -falloc-token-max=256 -debug-info-kind=line-tables-only -fsanitize=alloc-token -falloc-token-mode=typefunchash -falloc-token-emit-debug-info -emit-llvm %s -o - | FileCheck %s --check-prefix=DISABLED
// RUN: %clang_cc1 -triple x86_64-linux-gnu -O2 -falloc-token-max=256 -debug-info-kind=limited -dwarf-version=5 -split-dwarf-file %t.dwo -split-dwarf-output %t.dwo -fsanitize=alloc-token -falloc-token-mode=typefunchash -falloc-token-emit-debug-info -emit-obj %s -o %t.split.o
// RUN: llvm-dwarfdump --verify %t.dwo
// RUN: llvm-dwarfdump --debug-info %t.dwo | FileCheck %s --check-prefixes=DWARF,SPLIT --implicit-check-not=DW_TAG_constant
// RUN: llvm-dwarfdump --debug-line %t.split.o | FileCheck %s --check-prefix=FILES
// FILES: file_names[  1]:
// FILES-NEXT: name: "allocation.cc"
// FILES: file_names[  3]:
// FILES-NEXT: name: "caller.cc"
// IR-LABEL: define {{.*}}@_Z5firstv(
// IR: @__alloc_token_malloc(i64 {{[^,]+}}, i64 237){{.*}}!dbg ![[LOC:[0-9]+]]
// IR-NOT: !dbg.alloc_token.type
// IR: !llvm.dbg.alloc_token.enabled = !{![[ENABLED:[0-9]+]]}
// IR: !llvm.dbg.alloc_token.records = !{![[RECORD:[0-9]+]]}
// IR-DAG: ![[ENABLED]] = !{![[CU:[0-9]+]]}
// IR-DAG: ![[RECORD]] = !{![[CU]], i64 237, !"typefunchash", i64 256, !"Item", !"first", ![[LOC]], ![[ITEMTY:[0-9]+]]}
// IR-DAG: ![[ITEMTY]] = distinct !DICompositeType(tag: DW_TAG_structure_type, name: "Item"
// IR-DAG: ![[LOC]] = distinct !DILocation(line: 11, column: 10, scope: !{{[0-9]+}}, inlinedAt: ![[CALLER:[0-9]+]])
// IR-DAG: ![[CALLER]] = distinct !DILocation(line: 21, column: 30, scope: ![[SP:[0-9]+]])
// IR-DAG: ![[SP]] = distinct !DISubprogram(name: "first", {{.*}}unit: ![[CU]]
// DISABLED-NOT: !dbg.alloc_token.type
// DISABLED-NOT: llvm.dbg.alloc_token
// DWARF: {{^0x[0-9a-f]+:   }}DW_TAG_constant
// DWARF-NEXT: DW_AT_artificial (true)
// DWARF-NEXT: DW_AT_description ("allocation token")
// DWARF-NEXT: DW_AT_const_value (237)
// DWARF: {{^0x[0-9a-f]+:     }}DW_TAG_LLVM_annotation
// DWARF-NEXT: DW_AT_name ("mode")
// DWARF-NEXT: DW_AT_const_value ("typefunchash")
// DWARF: DW_TAG_LLVM_annotation
// DWARF-NEXT: DW_AT_name ("max_tokens")
// DWARF-NEXT: DW_AT_const_value (256)
// DWARF: DW_TAG_LLVM_annotation
// DWARF-NEXT: DW_AT_name ("type_name")
// DWARF-NEXT: DW_AT_const_value ("Item")
// DWARF: DW_TAG_LLVM_annotation
// DWARF-NEXT: DW_AT_name ("function_name")
// DWARF-NEXT: DW_AT_const_value ("first")
// DWARF: DW_TAG_LLVM_annotation
// DWARF-NEXT: DW_AT_name ("allocated_type")
// DWARF-NEXT: DW_AT_type ({{.*}}"Item")
// DWARF: DW_TAG_LLVM_annotation
// DWARF-NEXT: DW_AT_name ("alloc_token_location")
// OBJECT-NEXT: DW_AT_decl_file ("allocation.cc")
// SPLIT-NEXT: DW_AT_decl_file (0x01)
// DWARF-NEXT: DW_AT_decl_line (11)
// DWARF-NEXT: DW_AT_decl_column (10)
// DWARF-NOT: DW_AT_GNU_discriminator
// DWARF: DW_TAG_LLVM_annotation
// DWARF-NEXT: DW_AT_name ("alloc_token_location")
// OBJECT-NEXT: DW_AT_decl_file ("caller.cc")
// SPLIT-NEXT: DW_AT_decl_file (0x03)
// DWARF-NEXT: DW_AT_decl_line (21)
// DWARF-NEXT: DW_AT_decl_column (30)
// DWARF-NOT: DW_AT_GNU_discriminator
// DWARF: {{^0x[0-9a-f]+:     }}NULL

using size_t = decltype(sizeof(0));
extern "C" void *malloc(size_t) __attribute__((malloc));
struct Item { int value; };
#line 10 "allocation.cc"
__attribute__((malloc, always_inline)) inline void *wrapper(size_t n) {
  return malloc(n);
}
#line 20 "caller.cc"
Item *first() {
  return static_cast<Item *>(wrapper(sizeof(Item)));
}
