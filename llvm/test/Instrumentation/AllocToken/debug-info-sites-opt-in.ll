; After inlining, the containing function's CU controls recording, and
; !dbg.alloc_token.type travels across CU boundaries with the inlined call.
; RUN: opt -passes='always-inline,inferattrs,alloc-token<mode=typefunchash>,verify' -alloc-token-max=256 -S %s | FileCheck %s --check-prefix=FUNC
; RUN: opt -passes='always-inline,inferattrs,alloc-token<mode=typehash>,verify' -alloc-token-max=256 -S %s | FileCheck %s --check-prefix=TYPE
; FUNC: !llvm.dbg.alloc_token.enabled = !{![[ENABLED:[0-9]+]]}
; FUNC: !llvm.dbg.alloc_token.records = !{![[RECORD:[0-9]+]]}
; FUNC: ![[ENABLED]] = !{![[CU:[0-9]+]]}
; FUNC: ![[RECORD]] = !{![[CU]], i64 {{[0-9]+}}, !"typefunchash", i64 256, !"Item", !"disabled", !{{[0-9]+}}, ![[TY:[0-9]+]]}
; FUNC: ![[TY]] = !DICompositeType(tag: DW_TAG_structure_type, name: "Item"
; TYPE: !llvm.dbg.alloc_token.records = !{![[TREC:[0-9]+]]}
; TYPE: ![[TREC]] = !{![[CU:[0-9]+]], i64 {{[0-9]+}}, !"typehash", i64 256, !"Item", !"", null, ![[TTY:[0-9]+]]}
; TYPE: ![[TTY]] = !DICompositeType(tag: DW_TAG_structure_type, name: "Item"

target datalayout = "e-p:64:64"
declare ptr @malloc(i64)

define void @enabled() sanitize_alloc_token !dbg !4 {
  call void @from_disabled(), !dbg !13
  ret void
}
define void @disabled() sanitize_alloc_token !dbg !5 {
  call void @from_enabled(), !dbg !14
  ret void
}
define internal void @from_disabled() alwaysinline !dbg !11 {
  call ptr @malloc(i64 4), !dbg !15, !alloc_token !9, !dbg.alloc_token.type !17
  ret void
}
define internal void @from_enabled() alwaysinline !dbg !12 {
  call ptr @malloc(i64 4), !dbg !16, !alloc_token !8, !dbg.alloc_token.type !17
  ret void
}
!llvm.dbg.cu = !{!0, !1}
!llvm.module.flags = !{!2}
!llvm.dbg.alloc_token.enabled = !{!7}
!0 = distinct !DICompileUnit(language: DW_LANG_C11, file: !3, producer: "test", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!1 = distinct !DICompileUnit(language: DW_LANG_C11, file: !3, producer: "test", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!2 = !{i32 2, !"Debug Info Version", i32 3}
!3 = !DIFile(filename: "site.c", directory: "/tmp")
!4 = distinct !DISubprogram(name: "enabled", scope: !3, file: !3, type: !6, spFlags: DISPFlagDefinition, unit: !0)
!5 = distinct !DISubprogram(name: "disabled", scope: !3, file: !3, type: !6, spFlags: DISPFlagDefinition, unit: !1)
!6 = !DISubroutineType(types: !10)
!7 = !{!0}
!8 = !{!"Item", i1 false, !"enabled"}
!9 = !{!"Item", i1 false, !"disabled"}
!10 = !{}
!11 = distinct !DISubprogram(name: "from_disabled", scope: !3, file: !3, type: !6, spFlags: DISPFlagDefinition, unit: !1)
!12 = distinct !DISubprogram(name: "from_enabled", scope: !3, file: !3, type: !6, spFlags: DISPFlagDefinition, unit: !0)
!13 = !DILocation(line: 10, column: 1, scope: !4)
!14 = !DILocation(line: 20, column: 1, scope: !5)
!15 = !DILocation(line: 30, column: 1, scope: !11)
!16 = !DILocation(line: 40, column: 1, scope: !12)
!17 = !DICompositeType(tag: DW_TAG_structure_type, name: "Item", file: !3, line: 1, size: 32)
