; RUN: opt < %s -passes='inferattrs,alloc-token<mode=increment>,verify' -alloc-token-extended -S | FileCheck %s --check-prefix=INCREMENT
; RUN: opt < %s -passes='inferattrs,alloc-token<mode=random>,verify' -alloc-token-extended -rng-seed=0 -S | FileCheck %s --check-prefix=RANDOM
; INCREMENT: call ptr @__alloc_token_malloc(i32 4, i32 1)
; INCREMENT: call ptr @__alloc_token_malloc(i32 8, i32 2)
; INCREMENT: ret i32 3
; INCREMENT-DAG: !{!{{[0-9]+}}, i64 1, !"increment", i64 4294967295,
; INCREMENT-DAG: !{!{{[0-9]+}}, i64 2, !"increment", i64 4294967295,
; INCREMENT-DAG: !{!{{[0-9]+}}, i64 3, !"increment", i64 4294967295,
; The i32 operands print as signed values. Records retain their unsigned value.
; RANDOM: call ptr @__alloc_token_malloc(i32 4, i32 [[#%d,A:]])
; RANDOM: call ptr @__alloc_token_malloc(i32 8, i32 [[#%d,B:]])
; RANDOM: ret i32 [[#%d,C:]]
; RANDOM-DAG: !{!{{[0-9]+}}, i64 [[#A + 4294967296]], !"random", i64 4294967295,
; RANDOM-DAG: !{!{{[0-9]+}}, i64 [[#B + 4294967296]], !"random", i64 4294967295,
; RANDOM-DAG: !{!{{[0-9]+}}, i64 [[#C + 4294967296]], !"random", i64 4294967295,

target datalayout = "e-p:32:32"
declare ptr @custom(i32, ...)
declare ptr @malloc(i32)
declare i32 @llvm.alloc.token.id.i32(metadata)
define i32 @foo() sanitize_alloc_token !dbg !4 {
  call ptr (i32, ...) @custom(i32 4), !alloc_token !8
  call ptr @malloc(i32 4), !dbg !9, !alloc_token !8
  call ptr @malloc(i32 8), !dbg !10, !alloc_token !8
  %token = call i32 @llvm.alloc.token.id.i32(metadata !8), !dbg !11
  ret i32 %token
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
!7 = !{}
!8 = !{!"int", i1 false}
!9 = !DILocation(line: 10, scope: !4)
!10 = !DILocation(line: 11, scope: !4)
!11 = !DILocation(line: 12, scope: !4)
