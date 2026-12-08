; REQUIRES: x86-registered-target
; RUN: split-file %s %t
; RUN: opt -module-summary %t/caller.ll -o %t/caller.bc
; RUN: opt -module-summary %t/callee.ll -o %t/callee.bc
; RUN: llvm-lto -thinlto -o %t/index %t/caller.bc %t/callee.bc
; RUN: opt -passes=function-import -summary-file %t/index.thinlto.bc %t/caller.bc -S | FileCheck %s
; CHECK: define available_externally ptr @callee()
; CHECK: !dbg.alloc_token.type ![[TY:[0-9]+]]
; CHECK: !llvm.dbg.alloc_token.enabled = !{![[ENABLED:[0-9]+]]}
; CHECK: !llvm.dbg.alloc_token.records = !{![[RECORD:[0-9]+]]}
; CHECK: ![[ENABLED]] = !{![[CU:[0-9]+]]}
; CHECK: ![[RECORD]] = !{![[CU]], i64 7, !"typefunchash", i64 256, !"Item", !"callee", null, ![[TY]]}
; CHECK-DAG: ![[TY]] = !DICompositeType(tag: DW_TAG_structure_type, name: "Item"
;--- caller.ll
target triple = "x86_64-unknown-linux-gnu"
declare ptr @callee()
define ptr @caller() {
  %value = call ptr @callee()
  ret ptr %value
}
;--- callee.ll
target triple = "x86_64-unknown-linux-gnu"
declare ptr @malloc(i64)
define ptr @callee() !dbg !4 {
  %p = call ptr @malloc(i64 4), !alloc_token !8, !dbg.alloc_token.type !9
  ret ptr %p
}
!llvm.dbg.cu = !{!0}
!llvm.module.flags = !{!1}
!llvm.dbg.alloc_token.enabled = !{!5}
!llvm.dbg.alloc_token.records = !{!6}
!0 = distinct !DICompileUnit(language: DW_LANG_C_plus_plus, file: !2, producer: "test", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!1 = !{i32 2, !"Debug Info Version", i32 3}
!2 = !DIFile(filename: "callee.cc", directory: "/tmp")
!3 = !DISubroutineType(types: !7)
!4 = distinct !DISubprogram(name: "callee", scope: !2, file: !2, type: !3, spFlags: DISPFlagDefinition, unit: !0)
!5 = !{!0}
!6 = !{!0, i64 7, !"typefunchash", i64 256, !"Item", !"callee", null, !9}
!7 = !{}
!8 = !{!"Item", i1 false, !"callee"}
!9 = !DICompositeType(tag: DW_TAG_structure_type, name: "Item", file: !2, line: 1, size: 32)
