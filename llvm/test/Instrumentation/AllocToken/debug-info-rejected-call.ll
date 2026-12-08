; A rejected variadic allocator still consumes a token, as before debug mapping,
; and transient !dbg.alloc_token.type metadata is stripped from rejected and
; uninstrumented calls. Empty type names do not emit an allocated_type even if
; !dbg.alloc_token.type was attached in IR.
; RUN: opt -passes='inferattrs,alloc-token<mode=increment>,verify' -alloc-token-extended -S %s | FileCheck %s --check-prefix=INCREMENT
; RUN: opt -passes='inferattrs,alloc-token<mode=typefunchash>,verify' -alloc-token-extended -alloc-token-max=256 -S %s | FileCheck %s --check-prefix=DEBUG
; INCREMENT-NOT: !dbg.alloc_token.type
; INCREMENT: call ptr (i64, ...) @custom(i64 4), !alloc_token !{{[0-9]+$}}
; INCREMENT: call ptr @__alloc_token_malloc(i64 4, i64 1)
; INCREMENT: call ptr @__alloc_token_malloc(i64 8, i64 2)
; INCREMENT-LABEL: define void @uninstrumented()
; INCREMENT: call ptr @malloc(i64 4), !alloc_token !{{[0-9]+$}}
; DEBUG-NOT: !dbg.alloc_token.type
; DEBUG: call ptr (i64, ...) @custom(i64 4), !alloc_token !{{[0-9]+$}}
; DEBUG: call ptr @__alloc_token_malloc(i64 4, i64 [[TOKEN:[0-9]+]])
; DEBUG: call ptr @__alloc_token_malloc(i64 8, i64 [[UNKNOWN:[0-9]+]])
; DEBUG-LABEL: define void @uninstrumented()
; DEBUG: call ptr @malloc(i64 4), !alloc_token !{{[0-9]+$}}
; DEBUG: !llvm.dbg.alloc_token.records = !{![[RECORD:[0-9]+]], ![[EMPTY:[0-9]+]]}
; DEBUG-DAG: ![[RECORD]] = !{!{{[0-9]+}}, i64 [[TOKEN]], !"typefunchash", i64 256, !"int", !"foo", null, ![[INTTY:[0-9]+]]}
; DEBUG-DAG: ![[EMPTY]] = !{!{{[0-9]+}}, i64 [[UNKNOWN]], !"typefunchash", i64 256, !"", !"foo", null, null}
; DEBUG-DAG: ![[INTTY]] = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)

target datalayout = "e-p:64:64"
declare ptr @custom(i64, ...)
declare ptr @malloc(i64)
define void @foo() sanitize_alloc_token !dbg !4 {
  call ptr (i64, ...) @custom(i64 4), !alloc_token !8, !dbg.alloc_token.type !10
  call ptr @malloc(i64 4), !alloc_token !8, !dbg.alloc_token.type !10
  call ptr @malloc(i64 8), !alloc_token !9, !dbg.alloc_token.type !10
  ret void
}
define void @uninstrumented() !dbg !11 {
  call ptr @malloc(i64 4), !alloc_token !8, !dbg.alloc_token.type !10
  ret void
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
!8 = !{!"int", i1 false, !"foo"}
!9 = !{!"", i1 false, !"foo"}
!10 = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)
!11 = distinct !DISubprogram(name: "uninstrumented", scope: !2, file: !2, type: !3, spFlags: DISPFlagDefinition, unit: !0)
