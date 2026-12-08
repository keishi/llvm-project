; REQUIRES: x86-registered-target
; RUN: split-file %s %t
; RUN: llvm-link %t/plain.ll %t/annotated.ll -S -o %t/ab.raw.ll
; RUN: llvm-link %t/annotated.ll %t/plain.ll -S -o %t/ba.raw.ll
; RUN: opt -passes='inferattrs,alloc-token<mode=typehash>,verify' -alloc-token-max=1 %t/ab.raw.ll -S -o %t/ab.ll
; RUN: opt -passes='inferattrs,alloc-token<mode=typehash>,verify' -alloc-token-max=1 %t/ba.raw.ll -S -o %t/ba.ll
; RUN: FileCheck %s --input-file=%t/ab.ll --check-prefix=IR
; RUN: FileCheck %s --input-file=%t/ba.ll --check-prefix=IR
; RUN: llc -filetype=obj %t/ab.ll -o %t/ab.o
; RUN: llc -filetype=obj %t/ba.ll -o %t/ba.o
; RUN: llvm-dwarfdump --verify %t/ab.o
; RUN: llvm-dwarfdump --verify %t/ba.o
; RUN: llvm-dwarfdump --debug-info %t/ab.o | FileCheck %s --check-prefix=DWARF
; RUN: llvm-dwarfdump --debug-info %t/ba.o | FileCheck %s --check-prefix=DWARF
; IR: !llvm.dbg.alloc_token.records = !{![[RECORD:[0-9]+]]}
; IR: ![[RECORD]] = !{!{{[0-9]+}}, i64 0, !"typehash", i64 1, !"Item", !"", null, ![[TYPE:[0-9]+]]}
; DWARF: DW_AT_description ("allocation token")
; DWARF: DW_AT_const_value (0)
; DWARF: DW_AT_name ("allocated_type")
; DWARF: DW_AT_type ({{.*}}"Item")
;--- plain.ll
target triple = "x86_64-unknown-linux-gnu"
!llvm.dbg.cu = !{!0}
!llvm.module.flags = !{!1}
!0 = distinct !DICompileUnit(language: DW_LANG_C_plus_plus, file: !2, producer: "test", isOptimized: false, runtimeVersion: 0, emissionKind: FullDebug, retainedTypes: !3)
!1 = !{i32 2, !"Debug Info Version", i32 3}
!2 = !DIFile(filename: "plain.cc", directory: "/tmp")
!3 = !{!4}
!4 = distinct !DICompositeType(tag: DW_TAG_structure_type, name: "Item", file: !2, line: 1, size: 32, elements: !5, identifier: "_ZTS4Item")
!5 = !{}
;--- annotated.ll
target triple = "x86_64-unknown-linux-gnu"
!llvm.dbg.cu = !{!0}
!llvm.module.flags = !{!1}
!llvm.dbg.alloc_token.enabled = !{!9}
!0 = distinct !DICompileUnit(language: DW_LANG_C_plus_plus, file: !2, producer: "test", isOptimized: false, runtimeVersion: 0, emissionKind: FullDebug, retainedTypes: !3)
!1 = !{i32 2, !"Debug Info Version", i32 3}
!2 = !DIFile(filename: "annotated.cc", directory: "/tmp")
!3 = !{!4}
!4 = distinct !DICompositeType(tag: DW_TAG_structure_type, name: "Item", file: !2, line: 1, size: 32, elements: !5, identifier: "_ZTS4Item")
!5 = !{}
!9 = !{!0}
!10 = distinct !DISubprogram(name: "allocate", scope: !2, file: !2, type: !11, spFlags: DISPFlagDefinition, unit: !0)
!11 = !DISubroutineType(types: !5)
!12 = !{!"Item", i1 false}
!13 = !DILocation(line: 2, scope: !10)
declare ptr @malloc(i64)
define ptr @allocate() sanitize_alloc_token !dbg !10 {
  %p = call ptr @malloc(i64 4), !dbg !13, !alloc_token !12, !dbg.alloc_token.type !4
  ret ptr %p
}
