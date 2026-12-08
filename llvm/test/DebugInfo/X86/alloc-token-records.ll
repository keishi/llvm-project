; Records are independent CU children, including colliding tokens. Repeated
; identical records are emitted once, without requiring function DIEs.
; Zero discriminators are omitted; nonzero discriminators are emitted.
; RUN: llc -filetype=obj %s -o %t.o
; RUN: llvm-dwarfdump --verify %t.o
; RUN: llvm-dwarfdump --debug-info %t.o | FileCheck %s --implicit-check-not=DW_TAG_constant
; RUN: llc -dwarf-version=5 -accel-tables=Dwarf -filetype=obj %s -o %t.dwarf5.o
; RUN: llvm-dwarfdump --verify %t.dwarf5.o
; RUN: llc -dwarf-version=5 -split-dwarf-file=%t.dwo -filetype=obj %s -o %t.split.o
; RUN: llvm-objcopy --extract-dwo %t.split.o %t.dwo
; RUN: llvm-objcopy --strip-dwo %t.split.o
; RUN: llvm-dwarfdump --verify %t.split.o
; RUN: llvm-dwarfdump --verify %t.dwo
; RUN: llvm-dwarfdump --debug-info %t.dwo | FileCheck %s --implicit-check-not=DW_TAG_constant
; RUN: llvm-dwarfdump --debug-line %t.split.o | FileCheck %s --check-prefix=FILES
; RUN: llvm-dwarfdump --debug-info --show-form %t.o | FileCheck %s --check-prefix=UNSIGNED
; UNSIGNED: DW_AT_const_value [DW_FORM_udata] (9223372036854775809)
; UNSIGNED: DW_AT_const_value [DW_FORM_udata] (18446744073709551615)
; FILES: include_directories[  0] = "/tmp"
; FILES: file_names[  0]:
; FILES-NEXT: name: "site.c"
; CHECK: DW_TAG_compile_unit
; CHECK: {{^0x[0-9a-f]+:   }}DW_TAG_constant
; CHECK-NEXT: DW_AT_artificial (true)
; CHECK-NEXT: DW_AT_description ("allocation token")
; CHECK-NEXT: DW_AT_const_value (9223372036854775809)
; CHECK: DW_AT_name ("mode")
; CHECK-NEXT: DW_AT_const_value ("typefunchash")
; CHECK: DW_AT_name ("max_tokens")
; CHECK-NEXT: DW_AT_const_value (18446744073709551615)
; CHECK: DW_AT_name ("type_name")
; CHECK-NEXT: DW_AT_const_value ("First")
; CHECK: DW_AT_name ("function_name")
; CHECK-NEXT: DW_AT_const_value ("foo")
; CHECK: DW_AT_name ("allocated_type")
; CHECK-NEXT: DW_AT_type ({{.*}}"First")
; CHECK: DW_AT_name ("alloc_token_location")
; CHECK-NEXT: DW_AT_decl_file ({{"/tmp/site.c"|0x00}})
; CHECK-NOT: DW_AT_GNU_discriminator
; CHECK: {{^0x[0-9a-f]+:   }}DW_TAG_constant
; CHECK-NEXT: DW_AT_artificial (true)
; CHECK-NEXT: DW_AT_description ("allocation token")
; CHECK-NEXT: DW_AT_const_value (9223372036854775809)
; CHECK: DW_AT_name ("max_tokens")
; CHECK-NEXT: DW_AT_const_value (18446744073709551615)
; CHECK: DW_AT_name ("type_name")
; CHECK-NEXT: DW_AT_const_value ("Second")
; CHECK: DW_AT_name ("alloc_token_location")
; CHECK: DW_AT_decl_line (12)
; CHECK: DW_AT_GNU_discriminator (2)
; CHECK-NOT: DW_AT_description ("allocation token")
; CHECK-NOT: DW_TAG_subprogram

target triple = "x86_64-unknown-linux-gnu"
!llvm.dbg.cu = !{!0}
!llvm.module.flags = !{!1}
!llvm.dbg.alloc_token.records = !{!3, !3, !4}
!0 = distinct !DICompileUnit(language: DW_LANG_C11, file: !2, producer: "test", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!1 = !{i32 2, !"Debug Info Version", i32 3}
!2 = !DIFile(filename: "site.c", directory: "/tmp")
!3 = !{!0, i64 -9223372036854775807, !"typefunchash", i64 -1, !"First", !"foo", !6, !9}
!4 = !{!0, i64 -9223372036854775807, !"typefunchash", i64 -1, !"Second", !"bar", !11, null}
!5 = !DISubroutineType(types: !8)
!6 = !DILocation(line: 0, scope: !7)
!7 = distinct !DISubprogram(name: "foo", scope: !2, file: !2, type: !5, spFlags: DISPFlagDefinition, unit: !0)
!8 = !{}
!9 = !DICompositeType(tag: DW_TAG_structure_type, name: "First", file: !2, line: 1, size: 64)
!10 = !DILexicalBlockFile(scope: !7, file: !2, discriminator: 2)
!11 = !DILocation(line: 12, column: 3, scope: !10)
