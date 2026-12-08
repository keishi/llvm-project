; RUN: opt -passes='strip-dead-debug-info,verify' -S %s | FileCheck %s --check-prefixes=CHECK,BEFORE-DCE --implicit-check-not='producer: "dead"' --implicit-check-not='producer: "dead_marker"'
; RUN: opt -passes='globaldce,strip-dead-debug-info,verify' -S %s | FileCheck %s --check-prefixes=CHECK,AFTER-DCE --implicit-check-not='producer: "dead"' --implicit-check-not='producer: "dead_marker"'
; Records retain their owner and CUs reachable through type and inline scopes.
; Live instructions referencing !dbg.alloc_token.type retain type-scope CUs.
; Dead CUs are pruned from llvm.dbg.alloc_token.enabled rather than kept alive.
; CHECK: !llvm.dbg.cu = !{!{{[0-9]+}}, !{{[0-9]+}}, !{{[0-9]+}}, !{{[0-9]+}}, !{{[0-9]+}}}
; CHECK: !llvm.dbg.alloc_token.records = !{!{{[0-9]+}}, !{{[0-9]+}}}
; BEFORE-DCE: !llvm.dbg.alloc_token.enabled = !{!{{[0-9]+}}}
; AFTER-DCE: !llvm.dbg.alloc_token.enabled = !{!{{[0-9]+}}}
; CHECK-DAG: producer: "owner"
; CHECK-DAG: producer: "origin"
; CHECK-DAG: producer: "caller"
; CHECK-DAG: producer: "type"
; CHECK-DAG: producer: "live_inst_type"

declare ptr @malloc(i64)

define ptr @kept() !dbg !21 {
  %p = call ptr @malloc(i64 4), !dbg.alloc_token.type !22
  ret ptr %p
}

define internal void @removed() !dbg !11 {
  ret void
}
!llvm.module.flags = !{!20}
!llvm.dbg.cu = !{!0, !1, !2, !3, !4, !17, !23}
!llvm.dbg.alloc_token.records = !{!5, !6}
!llvm.dbg.alloc_token.enabled = !{!7, !24}
!0 = distinct !DICompileUnit(language: DW_LANG_C_plus_plus, file: !8, producer: "owner", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!1 = distinct !DICompileUnit(language: DW_LANG_C_plus_plus, file: !8, producer: "origin", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!2 = distinct !DICompileUnit(language: DW_LANG_C_plus_plus, file: !8, producer: "caller", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!3 = distinct !DICompileUnit(language: DW_LANG_C_plus_plus, file: !8, producer: "dead_marker", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!4 = distinct !DICompileUnit(language: DW_LANG_C_plus_plus, file: !8, producer: "dead", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!5 = !{!0, i64 7, !"typefunchash", i64 256, !"Item", !"origin", !9, null}
!6 = !{!0, i64 8, !"typehash", i64 256, !"Item", !"", null, !13}
!7 = !{!3}
!8 = !DIFile(filename: "site.cc", directory: "/tmp")
!9 = !DILocation(line: 7, scope: !10, inlinedAt: !12)
!10 = distinct !DISubprogram(name: "origin", scope: !8, file: !8, type: !14, spFlags: DISPFlagDefinition, unit: !1)
!11 = distinct !DISubprogram(name: "caller", scope: !8, file: !8, type: !14, spFlags: DISPFlagDefinition, unit: !2)
!12 = !DILocation(line: 9, scope: !11)
!13 = !DICompositeType(tag: DW_TAG_structure_type, name: "Item", scope: !16, file: !8, size: 32)
!14 = !DISubroutineType(types: !15)
!15 = !{}
!20 = !{i32 2, !"Debug Info Version", i32 3}
!16 = distinct !DISubprogram(name: "type_scope", scope: !8, file: !8, type: !14, spFlags: DISPFlagDefinition, unit: !17)
!17 = distinct !DICompileUnit(language: DW_LANG_C_plus_plus, file: !8, producer: "type", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!21 = distinct !DISubprogram(name: "kept", scope: !8, file: !8, type: !14, spFlags: DISPFlagDefinition, unit: !0)
!22 = !DICompositeType(tag: DW_TAG_structure_type, name: "LiveItem", scope: !25, file: !8, size: 32)
!23 = distinct !DICompileUnit(language: DW_LANG_C_plus_plus, file: !8, producer: "live_inst_type", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!24 = !{!0}
!25 = distinct !DISubprogram(name: "live_scope", scope: !8, file: !8, type: !14, spFlags: DISPFlagDefinition, unit: !23)
