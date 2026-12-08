; RUN: opt -passes='inferattrs,alloc-token<mode=typehash>,verify' -alloc-token-max=1 -S %s | FileCheck %s
; Repeated allocations of the same type collapse into a single CU-owned record
; without per-site locations, while failed inference retains its call location.
; Transient !dbg.alloc_token.type attachments are removed from replaced calls.
; CHECK-LABEL: define i64 @foo()
; CHECK-NOT: !dbg.alloc_token.type
; CHECK: !llvm.dbg.alloc_token.records = !{![[TYPE:[0-9]+]], ![[FALLBACK:[0-9]+]], ![[INT:[0-9]+]]}
; CHECK-DAG: ![[TYPE]] = !{![[OWNER:[0-9]+]], i64 0, !"typehash", i64 1, !"Item", !"", null, ![[ITEMTY:[0-9]+]]}
; CHECK-DAG: ![[FALLBACK]] = !{![[OWNER]], i64 0, !"typehash", i64 1, !"", !"", ![[LOC:[0-9]+]], null}
; CHECK-DAG: ![[INT]] = !{![[OWNER]], i64 0, !"typehash", i64 1, !"int", !"", null, ![[INTTY:[0-9]+]]}
; CHECK-DAG: ![[ITEMTY]] = !DICompositeType(tag: DW_TAG_structure_type, name: "Item"
; CHECK-DAG: ![[INTTY]] = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)
; CHECK-DAG: ![[LOC]] = !DILocation(line: 12, scope: !{{[0-9]+}})

target datalayout = "e-p:64:64"
declare ptr @malloc(i64)
declare i64 @llvm.alloc.token.id.i64(metadata)
define i64 @foo() sanitize_alloc_token !dbg !4 {
  call ptr @malloc(i64 4), !dbg !10, !alloc_token !8, !dbg.alloc_token.type !6
  call ptr @malloc(i64 4), !dbg !11, !alloc_token !8, !dbg.alloc_token.type !6
  call ptr @malloc(i64 8), !dbg !12
  %token = call i64 @llvm.alloc.token.id.i64(metadata !9), !dbg !13, !dbg.alloc_token.type !14
  ret i64 %token
}
!llvm.dbg.cu = !{!0}
!llvm.module.flags = !{!1}
!llvm.dbg.alloc_token.enabled = !{!5}
!0 = distinct !DICompileUnit(language: DW_LANG_C11, file: !2, producer: "test", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!1 = !{i32 2, !"Debug Info Version", i32 3}
!2 = !DIFile(filename: "site.c", directory: "/tmp")
!3 = !DISubroutineType(types: !7)
!4 = distinct !DISubprogram(name: "foo", scope: !2, file: !2, type: !3, spFlags: DISPFlagDefinition, unit: !0)
!5 = !{!0}
!6 = !DICompositeType(tag: DW_TAG_structure_type, name: "Item", file: !2, size: 32)
!7 = !{}
!8 = !{!"Item", i1 false}
!9 = !{!"int", i1 false}
!10 = !DILocation(line: 10, scope: !4)
!11 = !DILocation(line: 11, scope: !4)
!12 = !DILocation(line: 12, scope: !4)
!13 = !DILocation(line: 13, scope: !4)
!14 = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)
