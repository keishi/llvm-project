; RUN: opt < %s -passes='inferattrs,alloc-token<mode=increment>,verify' -alloc-token-extended -alloc-token-max=2 -S | FileCheck %s --check-prefix=CHECK -DMODE=increment
; RUN: opt < %s -passes='inferattrs,alloc-token<mode=increment>,verify' -alloc-token-extended -alloc-token-max=2 -S | FileCheck %s --check-prefix=INCREMENT
; RUN: opt < %s -passes='inferattrs,alloc-token<mode=random>,verify' -alloc-token-extended -rng-seed=7 -alloc-token-max=256 -S | FileCheck %s --check-prefix=CHECK -DMODE=random
; Recording must not consume additional tokens, including for rejected calls.
; RUN: opt < %s -passes='inferattrs,alloc-token<mode=increment>,strip' -alloc-token-extended -alloc-token-max=2 -S -o %t.enabled
; RUN: sed '/!llvm.dbg.alloc_token.enabled =/d' %s | opt -passes='inferattrs,alloc-token<mode=increment>,strip' -alloc-token-extended -alloc-token-max=2 -S -o %t.disabled
; RUN: diff %t.enabled %t.disabled
; RUN: opt < %s -passes='inferattrs,alloc-token<mode=random>,strip' -alloc-token-extended -rng-seed=7 -alloc-token-max=256 -S -o %t.enabled
; RUN: sed '/!llvm.dbg.alloc_token.enabled =/d' %s | opt -passes='inferattrs,alloc-token<mode=random>,strip' -alloc-token-extended -rng-seed=7 -alloc-token-max=256 -S -o %t.disabled
; RUN: diff %t.enabled %t.disabled

target datalayout = "e-p:64:64"
declare ptr @custom(i64, ...)
declare ptr @malloc(i64)
declare i64 @llvm.alloc.token.id.i64(metadata)
define i64 @foo() sanitize_alloc_token !dbg !4 {
; CHECK-LABEL: define i64 @foo()
; CHECK: call ptr (i64, ...) @custom(i64 4)
; CHECK: call ptr @__alloc_token_malloc(i64 4, i64 [[FIRST:[0-9]+]])
; CHECK: call ptr @__alloc_token_malloc(i64 8, i64 [[SECOND:[0-9]+]])
; CHECK: ret i64 [[INTRINSIC:[0-9]+]]
  call ptr (i64, ...) @custom(i64 4), !alloc_token !8
  call ptr @malloc(i64 4), !dbg !9, !alloc_token !8, !dbg.alloc_token.type !12
  call ptr @malloc(i64 8), !dbg !10, !alloc_token !8, !dbg.alloc_token.type !12
  %token = call i64 @llvm.alloc.token.id.i64(metadata !8), !dbg !11, !dbg.alloc_token.type !12
  ret i64 %token
}
; CHECK: !llvm.dbg.alloc_token.records = !{![[A:[0-9]+]], ![[B:[0-9]+]], ![[C:[0-9]+]]}
; CHECK-DAG: ![[A]] = !{![[CU:[0-9]+]], i64 [[FIRST]], !"[[MODE]]", i64 [[LIMIT:[0-9]+]], !"int", !"", ![[L1:[0-9]+]], ![[TY:[0-9]+]]}
; CHECK-DAG: ![[B]] = !{![[CU]], i64 [[SECOND]], !"[[MODE]]", i64 [[LIMIT]], !"int", !"", ![[L2:[0-9]+]], ![[TY]]}
; CHECK-DAG: ![[C]] = !{![[CU]], i64 [[INTRINSIC]], !"[[MODE]]", i64 [[LIMIT]], !"int", !"", ![[L3:[0-9]+]], ![[TY]]}
; CHECK-DAG: ![[L1]] = !DILocation(line: 10, scope: !{{[0-9]+}})
; CHECK-DAG: ![[L2]] = !DILocation(line: 11, scope: !{{[0-9]+}})
; CHECK-DAG: ![[L3]] = !DILocation(line: 12, scope: !{{[0-9]+}})
; CHECK-DAG: ![[TY]] = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)
; INCREMENT: call ptr @__alloc_token_malloc(i64 4, i64 1)
; INCREMENT: call ptr @__alloc_token_malloc(i64 8, i64 0)
; INCREMENT: ret i64 1

!llvm.dbg.cu = !{!0}
!llvm.module.flags = !{!1}
!llvm.dbg.alloc_token.enabled = !{!5}
!0 = distinct !DICompileUnit(language: DW_LANG_C11, file: !2, producer: "test", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!1 = !{i32 2, !"Debug Info Version", i32 3}
!2 = !DIFile(filename: "site.c", directory: "/tmp")
!3 = !DISubroutineType(types: !7)
!4 = distinct !DISubprogram(name: "foo", scope: !2, file: !2, type: !3, spFlags: DISPFlagDefinition, unit: !0)
!5 = !{!0}
!7 = !{}
!8 = !{!"int", i1 false}
!9 = !DILocation(line: 10, scope: !4)
!10 = !DILocation(line: 11, scope: !4)
!11 = !DILocation(line: 12, scope: !4)
!12 = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)
