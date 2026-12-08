; Verify append, complete-record deduplication, intrinsic recording, missing
; DebugLoc, fallback tokens, allocated DIType retention, transient attachment
; cleanup, and pass rerun safety.
; RUN: opt -passes='inferattrs,alloc-token<mode=typefunchash>,alloc-token<mode=typefunchash>,verify' -alloc-token-max=256 -S %s | FileCheck %s

target datalayout = "e-m:e-p:64:64-i64:64-n8:16:32:64-S128"
declare i64 @llvm.alloc.token.id.i64(metadata)
declare ptr @malloc(i64) noinline
declare ptr @__alloc_token_malloc(i64, i64) noinline

define void @foo() sanitize_alloc_token !dbg !4 {
; CHECK-LABEL: define void @foo()
; CHECK: call ptr @__alloc_token_malloc(i64 8, i64 7)
; CHECK: call ptr @__alloc_token_malloc(i64 4, i64 [[TOKEN:[0-9]+]])
; CHECK-NOT: !dbg.alloc_token.type
; CHECK: call ptr @__alloc_token_malloc(i64 16, i64 0)
  call ptr @__alloc_token_malloc(i64 8, i64 7)
  call ptr @malloc(i64 4), !alloc_token !8, !dbg.alloc_token.type !10
  call ptr @malloc(i64 4), !alloc_token !8, !dbg.alloc_token.type !10
  call ptr @malloc(i64 16)
  %token = call i64 @llvm.alloc.token.id.i64(metadata !9), !dbg.alloc_token.type !11
  ret void
}

; CHECK: !llvm.dbg.alloc_token.records = !{![[OLD:[0-9]+]], ![[NEW:[0-9]+]], ![[FALLBACK:[0-9]+]], ![[INTRINSIC:[0-9]+]]}
; CHECK-DAG: ![[OLD]] = !{![[CU:[0-9]+]], i64 7, !"typefunchash", i64 256, !"old", !"foo", null, null}
; CHECK-DAG: ![[NEW]] = !{![[CU]], i64 [[TOKEN]], !"typefunchash", i64 256, !"int", !"foo", null, ![[INT:[0-9]+]]}
; CHECK-DAG: ![[FALLBACK]] = !{![[CU]], i64 0, !"typefunchash", i64 256, !"", !"", null, null}
; CHECK-DAG: ![[INTRINSIC]] = !{![[CU]], i64 {{[0-9]+}}, !"typefunchash", i64 256, !"long", !"foo", null, ![[LONG:[0-9]+]]}
; CHECK-DAG: ![[INT]] = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)
; CHECK-DAG: ![[LONG]] = !DIBasicType(name: "long", size: 64, encoding: DW_ATE_signed)

!llvm.dbg.cu = !{!0}
!llvm.module.flags = !{!1}
!0 = distinct !DICompileUnit(language: DW_LANG_C11, file: !2, producer: "test", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!1 = !{i32 2, !"Debug Info Version", i32 3}
!2 = !DIFile(filename: "site.c", directory: "/tmp")
!3 = !DISubroutineType(types: !7)
!4 = distinct !DISubprogram(name: "foo", scope: !2, file: !2, line: 1, type: !3, scopeLine: 1, spFlags: DISPFlagDefinition, unit: !0)
!llvm.dbg.alloc_token.enabled = !{!5}
!llvm.dbg.alloc_token.records = !{!6}
!5 = !{!0}
!6 = !{!0, i64 7, !"typefunchash", i64 256, !"old", !"foo", null, null}
!7 = !{}
!8 = !{!"int", i1 false, !"foo"}
!9 = !{!"long", i1 false, !"foo"}
!10 = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)
!11 = !DIBasicType(name: "long", size: 64, encoding: DW_ATE_signed)
