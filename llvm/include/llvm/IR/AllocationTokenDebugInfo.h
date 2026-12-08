//===- AllocationTokenDebugInfo.h - Token mappings --------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_IR_ALLOCATIONTOKENDEBUGINFO_H
#define LLVM_IR_ALLOCATIONTOKENDEBUGINFO_H

#include "llvm/ADT/StringRef.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/DebugInfoMetadata.h"
#include "llvm/Support/AllocToken.h"
#include <cassert>
#include <cstdint>
#include <optional>

namespace llvm {

inline constexpr StringLiteral AllocationTokenRecordsMD =
    "llvm.dbg.alloc_token.records";
inline constexpr StringLiteral AllocationTokenEnabledMD =
    "llvm.dbg.alloc_token.enabled";

/// A view of a validated allocation-token debug record. See
/// SourceLevelDebugging for the schema, ownership, and lifetime of these
/// records.
class AllocationTokenDebugRecord {
  const MDNode &Node;

public:
  enum Operand {
    Unit,
    Token,
    Mode,
    Maximum,
    TypeName,
    FunctionName,
    Location,
    Type,
    NumOperands
  };

  explicit AllocationTokenDebugRecord(const MDNode &Node) : Node(Node) {
    assert(getError(Node).empty() && "invalid allocation-token debug record");
  }

  static StringRef getError(const MDNode &Node) {
    if (!isa<MDTuple>(Node) || !Node.isUniqued())
      return "expected a uniqued tuple";
    if (Node.getNumOperands() != NumOperands)
      return "expected eight operands";
    auto *CU = dyn_cast_or_null<DICompileUnit>(Node.getOperand(Unit));
    if (!CU || CU->getEmissionKind() != DICompileUnit::FullDebug)
      return "expected a full-debug compile unit";
    for (unsigned Index : {Token, Maximum}) {
      const auto *Value =
          mdconst::dyn_extract_or_null<ConstantInt>(Node.getOperand(Index));
      if (!Value || Value->getBitWidth() != 64)
        return "expected an i64 token and limit";
    }
    if (mdconst::extract<ConstantInt>(Node.getOperand(Maximum))->isZero())
      return "expected a nonzero token limit";
    const auto *Name = dyn_cast_or_null<MDString>(Node.getOperand(Mode));
    auto M =
        Name ? getAllocTokenModeFromString(Name->getString()) : std::nullopt;
    if (!M || getAllocTokenModeAsString(*M) != Name->getString())
      return "expected a canonical allocation-token mode";
    if (!isa_and_nonnull<MDString>(Node.getOperand(TypeName)) ||
        !isa_and_nonnull<MDString>(Node.getOperand(FunctionName)))
      return "expected type and function name strings";
    if (Node.getOperand(Location) &&
        !isa<DILocation>(Node.getOperand(Location)))
      return "expected a debug location or null";
    if (Node.getOperand(Type) && !isa<DIType>(Node.getOperand(Type)))
      return "expected a debug type or null";
    return {};
  }

  static MDNode *get(DICompileUnit *CU, uint64_t Token, AllocTokenMode Mode,
                     uint64_t Maximum, StringRef TypeName,
                     StringRef FunctionName, DILocation *Location,
                     DIType *Type = nullptr) {
    LLVMContext &Ctx = CU->getContext();
    auto Integer = [&](uint64_t Value) -> Metadata * {
      return ConstantAsMetadata::get(
          ConstantInt::get(llvm::Type::getInt64Ty(Ctx), Value));
    };
    return MDNode::get(Ctx,
                       {CU, Integer(Token),
                        MDString::get(Ctx, getAllocTokenModeAsString(Mode)),
                        Integer(Maximum), MDString::get(Ctx, TypeName),
                        MDString::get(Ctx, FunctionName), Location, Type});
  }

  DICompileUnit *getUnit() const {
    return cast<DICompileUnit>(Node.getOperand(Unit));
  }

  uint64_t getToken() const {
    return mdconst::extract<ConstantInt>(Node.getOperand(Token))
        ->getZExtValue();
  }

  StringRef getMode() const {
    return cast<MDString>(Node.getOperand(Mode))->getString();
  }

  uint64_t getMaximum() const {
    return mdconst::extract<ConstantInt>(Node.getOperand(Maximum))
        ->getZExtValue();
  }

  StringRef getTypeName() const {
    return cast<MDString>(Node.getOperand(TypeName))->getString();
  }

  StringRef getFunctionName() const {
    return cast<MDString>(Node.getOperand(FunctionName))->getString();
  }

  DILocation *getLocation() const {
    return cast_or_null<DILocation>(Node.getOperand(Location));
  }

  DIType *getType() const {
    return cast_or_null<DIType>(Node.getOperand(Type));
  }
};

} // namespace llvm

#endif // LLVM_IR_ALLOCATIONTOKENDEBUGINFO_H
