; RUN: split-file %s %t
; RUN: cat %t/base.ll %t/count.ll > %t/input.ll
; RUN: not llvm-as -disable-auto-upgrade-debug-info %t/input.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=COUNT
; COUNT: invalid allocation-token debug record: expected eight operands
; RUN: cat %t/base.ll %t/token.ll > %t/input.ll
; RUN: not llvm-as -disable-auto-upgrade-debug-info %t/input.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=TOKEN
; TOKEN: invalid allocation-token debug record: expected an i64 token and limit
; RUN: cat %t/base.ll %t/limit.ll > %t/input.ll
; RUN: not llvm-as -disable-auto-upgrade-debug-info %t/input.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=LIMIT
; LIMIT: invalid allocation-token debug record: expected a nonzero token limit
; RUN: cat %t/base.ll %t/mode.ll > %t/input.ll
; RUN: not llvm-as -disable-auto-upgrade-debug-info %t/input.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=MODE
; MODE: invalid allocation-token debug record: expected a canonical allocation-token mode
; RUN: cat %t/base.ll %t/default_mode.ll > %t/input.ll
; RUN: not llvm-as -disable-auto-upgrade-debug-info %t/input.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=MODE
; RUN: cat %t/base.ll %t/name.ll > %t/input.ll
; RUN: not llvm-as -disable-auto-upgrade-debug-info %t/input.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=NAME
; NAME: invalid allocation-token debug record: expected type and function name strings
; RUN: cat %t/base.ll %t/location.ll > %t/input.ll
; RUN: not llvm-as -disable-auto-upgrade-debug-info %t/input.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=LOCATION
; LOCATION: invalid allocation-token debug record: expected a debug location or null
; RUN: cat %t/base.ll %t/type.ll > %t/input.ll
; RUN: not llvm-as -disable-auto-upgrade-debug-info %t/input.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=TYPE
; TYPE: invalid allocation-token debug record: expected a debug type or null
; RUN: cat %t/base.ll %t/marker.ll > %t/input.ll
; RUN: not llvm-as -disable-auto-upgrade-debug-info %t/input.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=MARKER
; MARKER: invalid allocation-token compile-unit marker
; RUN: cat %t/base.ll %t/marker_lt.ll > %t/input.ll
; RUN: not llvm-as -disable-auto-upgrade-debug-info %t/input.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=MARKER
; RUN: cat %t/base.ll %t/distinct.ll > %t/input.ll
; RUN: not llvm-as -disable-auto-upgrade-debug-info %t/input.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=DISTINCT
; DISTINCT: invalid allocation-token debug record: expected a uniqued tuple
; RUN: cat %t/base.ll %t/inst_noncall.ll > %t/input.ll
; RUN: not llvm-as -disable-auto-upgrade-debug-info %t/input.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=NONCALL
; NONCALL: !dbg.alloc_token.type should only exist on calls
; RUN: cat %t/base.ll %t/inst_nontype.ll > %t/input.ll
; RUN: not llvm-as -disable-auto-upgrade-debug-info %t/input.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=NONTYPE
; NONTYPE: !dbg.alloc_token.type must reference a debug type

;--- base.ll
!llvm.dbg.cu = !{!0}
!llvm.module.flags = !{!1}
!0 = distinct !DICompileUnit(language: DW_LANG_C11, file: !2, producer: "test", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!1 = !{i32 2, !"Debug Info Version", i32 3}
!2 = !DIFile(filename: "site.c", directory: "/tmp")

;--- count.ll
!llvm.dbg.alloc_token.records = !{!3}
!3 = !{!0}

;--- token.ll
!llvm.dbg.alloc_token.records = !{!3}
!3 = !{!0, i32 7, !"typefunchash", i64 256, !"int", !"foo", null, null}

;--- limit.ll
!llvm.dbg.alloc_token.records = !{!3}
!3 = !{!0, i64 7, !"typefunchash", i64 0, !"int", !"foo", null, null}

;--- mode.ll
!llvm.dbg.alloc_token.records = !{!3}
!3 = !{!0, i64 7, !"unknown", i64 256, !"int", !"foo", null, null}

;--- default_mode.ll
!llvm.dbg.alloc_token.records = !{!3}
!3 = !{!0, i64 7, !"default", i64 256, !"int", !"foo", null, null}

;--- name.ll
!llvm.dbg.alloc_token.records = !{!3}
!3 = !{!0, i64 7, !"typefunchash", i64 256, i32 0, !"foo", null, null}

;--- location.ll
!llvm.dbg.alloc_token.records = !{!3}
!3 = !{!0, i64 7, !"typefunchash", i64 256, !"int", !"foo", !2, null}

;--- type.ll
!llvm.dbg.alloc_token.records = !{!3}
!3 = !{!0, i64 7, !"typefunchash", i64 256, !"int", !"foo", null, !2}

;--- marker.ll
!llvm.dbg.alloc_token.enabled = !{!3}
!3 = !{i64 7}

;--- marker_lt.ll
!llvm.dbg.alloc_token.enabled = !{!4}
!3 = distinct !DICompileUnit(language: DW_LANG_C11, file: !2, producer: "lt", isOptimized: true, runtimeVersion: 0, emissionKind: LineTablesOnly)
!4 = !{!3}

;--- distinct.ll
!llvm.dbg.alloc_token.records = !{!3}
!3 = distinct !{!0, i64 7, !"typefunchash", i64 256, !"Item", !"foo", null, null}

;--- inst_noncall.ll
define void @f() {
  ret void, !dbg.alloc_token.type !3
}
!3 = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)

;--- inst_nontype.ll
declare ptr @malloc(i64)
define ptr @f() {
  %p = call ptr @malloc(i64 4), !dbg.alloc_token.type !2
  ret ptr %p
}
