; Verify propagation and merging of !dbg.alloc_token.type alongside !alloc_token
; across wrapper inlining, realloc(null, n) -> malloc(n), DSE malloc+memset ->
; calloc, and SimplifyCFG call merging.
; RUN: opt -passes='inline,dse,instcombine,simplifycfg,verify' -S %s | FileCheck %s

declare noalias ptr @malloc(i64) allockind("alloc,uninitialized")
declare noalias ptr @calloc(i64, i64) allockind("alloc,zeroed")
declare ptr @realloc(ptr, i64)
declare void @llvm.memset.p0.i64(ptr, i8, i64, i1)

define internal ptr @wrapper(i64 %n) alwaysinline {
  %p = call ptr @malloc(i64 %n)
  ret ptr %p
}

define internal ptr @wrapper_stale_inner(i64 %n) alwaysinline {
  %p = call ptr @malloc(i64 %n), !alloc_token !10, !dbg.alloc_token.type !6
  ret ptr %p
}

; CHECK-LABEL: define ptr @via_wrapper()
; CHECK: call {{.*}}ptr @malloc(i64 8), !alloc_token ![[TOK:[0-9]+]], !dbg.alloc_token.type ![[TY:[0-9]+]]
define ptr @via_wrapper() {
  %p = call ptr @wrapper(i64 8), !alloc_token !4, !dbg.alloc_token.type !5
  ret ptr %p
}

; When the caller overrides !alloc_token without !dbg.alloc_token.type, any
; stale !dbg.alloc_token.type on the inner call must be cleared.
; CHECK-LABEL: define ptr @via_wrapper_clears_stale_type()
; CHECK: call {{.*}}ptr @malloc(i64 8), !alloc_token ![[TOK]]{{$}}
define ptr @via_wrapper_clears_stale_type() {
  %p = call ptr @wrapper_stale_inner(i64 8), !alloc_token !4
  ret ptr %p
}

; CHECK-LABEL: define ptr @via_realloc()
; CHECK: call {{.*}}ptr @malloc(i64 8), !alloc_token ![[TOK]], !dbg.alloc_token.type ![[TY]]
define ptr @via_realloc() {
  %p = call ptr @realloc(ptr null, i64 8), !alloc_token !4, !dbg.alloc_token.type !5
  ret ptr %p
}

; CHECK-LABEL: define ptr @via_dse_calloc()
; CHECK: call {{.*}}ptr @calloc(i64 1, i64 16), !alloc_token ![[TOK]], !dbg.alloc_token.type ![[TY]]
define ptr @via_dse_calloc() {
  %p = tail call ptr @malloc(i64 16), !alloc_token !4, !dbg.alloc_token.type !5
  call void @llvm.memset.p0.i64(ptr %p, i8 0, i64 16, i1 false)
  ret ptr %p
}

; CHECK-LABEL: define ptr @combine_same_type(
; CHECK: call {{.*}}ptr @malloc(i64 8), !alloc_token ![[TOK]], !dbg.alloc_token.type ![[TY]]
define ptr @combine_same_type(i1 %c) {
entry:
  br i1 %c, label %then, label %else
then:
  %a = call ptr @malloc(i64 8), !alloc_token !4, !dbg.alloc_token.type !5
  br label %end
else:
  %b = call ptr @malloc(i64 8), !alloc_token !4, !dbg.alloc_token.type !5
  br label %end
end:
  %r = phi ptr [ %a, %then ], [ %b, %else ]
  ret ptr %r
}

; Same type name and DIType across different functions preserves the DIType.
; CHECK-LABEL: define ptr @combine_same_type_diff_func(
; CHECK: call {{.*}}ptr @malloc(i64 8), !alloc_token ![[MERGED_FUNC:[0-9]+]], !dbg.alloc_token.type ![[TY]]
define ptr @combine_same_type_diff_func(i1 %c) {
entry:
  br i1 %c, label %then, label %else
then:
  %a = call ptr @malloc(i64 8), !alloc_token !7, !dbg.alloc_token.type !5
  br label %end
else:
  %b = call ptr @malloc(i64 8), !alloc_token !8, !dbg.alloc_token.type !5
  br label %end
end:
  %r = phi ptr [ %a, %then ], [ %b, %else ]
  ret ptr %r
}

; Merging distinct types drops !dbg.alloc_token.type.
; CHECK-LABEL: define ptr @combine_diff_type(
; CHECK: call {{.*}}ptr @malloc(i64 8), !alloc_token ![[MERGED_TYPE:[0-9]+]]{{$}}
define ptr @combine_diff_type(i1 %c) {
entry:
  br i1 %c, label %then, label %else
then:
  %a = call ptr @malloc(i64 8), !alloc_token !4, !dbg.alloc_token.type !5
  br label %end
else:
  %b = call ptr @malloc(i64 8), !alloc_token !9, !dbg.alloc_token.type !6
  br label %end
end:
  %r = phi ptr [ %a, %then ], [ %b, %else ]
  ret ptr %r
}

; Merging distinct type names pointing to the same DIType drops the DIType.
; CHECK-LABEL: define ptr @combine_same_ditype_diff_name(
; CHECK: call {{.*}}ptr @malloc(i64 8), !alloc_token ![[MERGED_ALIAS:[0-9]+]]{{$}}
define ptr @combine_same_ditype_diff_name(i1 %c) {
entry:
  br i1 %c, label %then, label %else
then:
  %a = call ptr @malloc(i64 8), !alloc_token !4, !dbg.alloc_token.type !5
  br label %end
else:
  %b = call ptr @malloc(i64 8), !alloc_token !11, !dbg.alloc_token.type !5
  br label %end
end:
  %r = phi ptr [ %a, %then ], [ %b, %else ]
  ret ptr %r
}

; Merging when only one branch carries !dbg.alloc_token.type drops it.
; CHECK-LABEL: define ptr @combine_missing_type(
; CHECK: call {{.*}}ptr @malloc(i64 8), !alloc_token ![[TOK]]{{$}}
define ptr @combine_missing_type(i1 %c) {
entry:
  br i1 %c, label %then, label %else
then:
  %a = call ptr @malloc(i64 8), !alloc_token !4, !dbg.alloc_token.type !5
  br label %end
else:
  %b = call ptr @malloc(i64 8), !alloc_token !4
  br label %end
end:
  %r = phi ptr [ %a, %then ], [ %b, %else ]
  ret ptr %r
}

; Merging when !alloc_token is dropped also drops !dbg.alloc_token.type.
; CHECK-LABEL: define ptr @combine_missing_token(
; CHECK: call {{.*}}ptr @malloc(i64 8){{$}}
define ptr @combine_missing_token(i1 %c) {
entry:
  br i1 %c, label %then, label %else
then:
  %a = call ptr @malloc(i64 8), !alloc_token !4, !dbg.alloc_token.type !5
  br label %end
else:
  %b = call ptr @malloc(i64 8), !dbg.alloc_token.type !5
  br label %end
end:
  %r = phi ptr [ %a, %then ], [ %b, %else ]
  ret ptr %r
}

; CHECK-DAG: ![[TOK]] = !{!"Item", i1 false}
; CHECK-DAG: ![[TY]] = !DICompositeType(tag: DW_TAG_structure_type, name: "Item"
; CHECK-DAG: ![[MERGED_FUNC]] = !{!"Item", i1 false, !"f1|f2"}
; CHECK-DAG: ![[MERGED_TYPE]] = !{!"Item|Other", i1 false}
; CHECK-DAG: ![[MERGED_ALIAS]] = !{!"Item|ItemAlias", i1 false}

!llvm.dbg.cu = !{!0}
!llvm.module.flags = !{!1}
!0 = distinct !DICompileUnit(language: DW_LANG_C_plus_plus, file: !2, producer: "test", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!1 = !{i32 2, !"Debug Info Version", i32 3}
!2 = !DIFile(filename: "wrap.cc", directory: "/tmp")
!4 = !{!"Item", i1 false}
!5 = !DICompositeType(tag: DW_TAG_structure_type, name: "Item", file: !2, line: 1, size: 64)
!6 = !DICompositeType(tag: DW_TAG_structure_type, name: "Other", file: !2, line: 2, size: 64)
!7 = !{!"Item", i1 false, !"f1"}
!8 = !{!"Item", i1 false, !"f2"}
!9 = !{!"Other", i1 false}
!10 = !{!"", i1 false, !"wrapper_stale_inner"}
!11 = !{!"ItemAlias", i1 false}
