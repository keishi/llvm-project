; REQUIRES: x86-registered-target
; Non-UTF-8 strings retain their original bytes in IR and DWARF.
; RUN: opt -passes='inferattrs,alloc-token<mode=typefunchash>' -alloc-token-max=256 -S %s | FileCheck %s
; RUN: opt -passes='inferattrs,alloc-token<mode=typefunchash>' -alloc-token-max=256 -S %s -o %t.ll
; RUN: llc -filetype=obj %t.ll -o %t.o
; RUN: llvm-dwarfdump --verify %t.o
; RUN: llvm-dwarfdump --debug-info %t.o | %python -c "import sys; sys.stdout.write(sys.stdin.buffer.read().decode('ascii', 'backslashreplace'))" | FileCheck %s --check-prefix=DWARF
; CHECK: !{!{{[0-9]+}}, i64 {{[0-9]+}}, !"typefunchash", i64 256, !"bad\FFtype", !"fo\FEo", !{{[0-9]+}}, null}
; DWARF: DW_AT_description ("allocation token")
; DWARF: DW_AT_name ("type_name")
; DWARF: DW_AT_const_value ("bad\377type")
; DWARF: DW_AT_name ("function_name")
; DWARF: DW_AT_const_value ("fo\376o")
; DWARF: DW_AT_name ("alloc_token_location")
; DWARF: DW_AT_decl_file ("/tmp\xfe/site\xff.c")
; DWARF-NEXT: DW_AT_decl_line (7)
; DWARF-NEXT: DW_AT_decl_column (9)

target triple = "x86_64-unknown-linux-gnu"
target datalayout = "e-m:e-p:64:64-i64:64-n8:16:32:64-S128"
declare ptr @malloc(i64) noinline
declare ptr @__alloc_token_malloc(i64, i64) noinline

define void @foo() sanitize_alloc_token !dbg !4 {
  call ptr @__alloc_token_malloc(i64 8, i64 7)
  call ptr @malloc(i64 4), !dbg !9, !alloc_token !8
  ret void
}

!llvm.dbg.cu = !{!0}
!llvm.module.flags = !{!1}
!0 = distinct !DICompileUnit(language: DW_LANG_C11, file: !2, producer: "test", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!1 = !{i32 2, !"Debug Info Version", i32 3}
!2 = !DIFile(filename: "site\FF.c", directory: "/tmp\FE")
!3 = !DISubroutineType(types: !7)
!4 = distinct !DISubprogram(name: "foo", scope: !2, file: !2, line: 1, type: !3, scopeLine: 1, spFlags: DISPFlagDefinition, unit: !0)
!llvm.dbg.alloc_token.enabled = !{!5}
!5 = !{!0}
!7 = !{}
!8 = !{!"bad\FFtype", i1 false, !"fo\FEo"}
!9 = !DILocation(line: 7, column: 9, scope: !4)
