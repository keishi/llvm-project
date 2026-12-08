; RUN: opt -strip-debug -passes=verify -S %s | FileCheck %s --check-prefix=STRIP
; RUN: opt -passes='strip-nonlinetable-debuginfo,verify' -S %s | FileCheck %s --check-prefix=LINES
; RUN: opt -passes='strip-nonlinetable-debuginfo,inferattrs,alloc-token<mode=typefunchash>,verify' -S %s | FileCheck %s --check-prefix=LINES
; STRIP-NOT: llvm.dbg.alloc_token
; STRIP-NOT: dbg.alloc_token.type
; STRIP-NOT: DICompileUnit
; STRIP-NOT: DILocation
; STRIP-NOT: /alloc_token_strip_dir
; LINES-NOT: llvm.dbg.alloc_token
; LINES-NOT: dbg.alloc_token.type
; LINES: emissionKind: LineTablesOnly
; LINES-NOT: llvm.dbg.alloc_token
; LINES-NOT: dbg.alloc_token.type

target datalayout = "e-m:e-p:64:64-i64:64-n8:16:32:64-S128"
declare i64 @llvm.alloc.token.id.i64(metadata)
declare ptr @malloc(i64) noinline
declare ptr @__alloc_token_malloc(i64, i64) noinline

define void @foo() sanitize_alloc_token !dbg !4 {
  call ptr @__alloc_token_malloc(i64 8, i64 7)
  call ptr @malloc(i64 4), !alloc_token !8, !dbg.alloc_token.type !11
  call ptr @malloc(i64 4), !alloc_token !8
  call ptr @malloc(i64 16)
  %token = call i64 @llvm.alloc.token.id.i64(metadata !9), !dbg.alloc_token.type !11
  ret void
}

!llvm.dbg.cu = !{!0}
!llvm.module.flags = !{!1}
!0 = distinct !DICompileUnit(language: DW_LANG_C11, file: !2, producer: "test", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!1 = !{i32 2, !"Debug Info Version", i32 3}
!2 = !DIFile(filename: "site.c", directory: "/alloc_token_strip_dir")
!3 = !DISubroutineType(types: !7)
!4 = distinct !DISubprogram(name: "foo", scope: !2, file: !2, line: 1, type: !3, scopeLine: 1, spFlags: DISPFlagDefinition, unit: !0)
!llvm.dbg.alloc_token.enabled = !{!5}
!llvm.dbg.alloc_token.records = !{!6}
!5 = !{!0}
!6 = !{!0, i64 7, !"typefunchash", i64 256, !"old", !"foo", !10, !11}
!7 = !{}
!8 = !{!"int", i1 false, !"foo"}
!9 = !{!"long", i1 false, !"foo"}
!10 = !DILocation(line: 7, column: 9, scope: !4)
!11 = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)
