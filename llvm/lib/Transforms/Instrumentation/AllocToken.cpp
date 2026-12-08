//===- AllocToken.cpp - Allocation token instrumentation ------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file implements AllocToken, an instrumentation pass that
// replaces allocation calls with token-enabled versions.
//
//===----------------------------------------------------------------------===//

#include "llvm/Transforms/Instrumentation/AllocToken.h"
#include "InstrumentationOptions.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/STLFunctionalExtras.h"
#include "llvm/ADT/SmallPtrSet.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/Statistic.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/Analysis/MemoryBuiltins.h"
#include "llvm/Analysis/OptimizationRemarkEmitter.h"
#include "llvm/Analysis/TargetLibraryInfo.h"
#include "llvm/IR/AllocationTokenDebugInfo.h"
#include "llvm/IR/Analysis.h"
#include "llvm/IR/Attributes.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/DebugInfoMetadata.h"
#include "llvm/IR/DerivedTypes.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/GlobalValue.h"
#include "llvm/IR/IRBuilder.h"
#include "llvm/IR/InstIterator.h"
#include "llvm/IR/InstrTypes.h"
#include "llvm/IR/Instructions.h"
#include "llvm/IR/IntrinsicInst.h"
#include "llvm/IR/Metadata.h"
#include "llvm/IR/Module.h"
#include "llvm/IR/PassManager.h"
#include "llvm/IR/Type.h"
#include "llvm/Support/AllocToken.h"
#include "llvm/Support/Casting.h"
#include "llvm/Support/Compiler.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Support/RandomNumberGenerator.h"
#include "llvm/Support/SipHash.h"
#include <cassert>
#include <cstdint>
#include <memory>
#include <optional>
#include <string>
#include <utility>
#include <variant>

using namespace llvm;
using TokenMode = AllocTokenMode;

#define DEBUG_TYPE "alloc-token"

namespace {

//===--- Statistics -------------------------------------------------------===//

STATISTIC(NumFunctionsModified, "Functions modified");
STATISTIC(NumAllocationsInstrumented, "Allocations instrumented");

//===----------------------------------------------------------------------===//

/// Returns the !alloc_token metadata if available.
///
/// Expected format is: !{<type-name>, <contains-pointer>[, <function-name>]}
MDNode *getAllocTokenMetadata(const CallBase &CB) {
  MDNode *Ret = nullptr;
  if (auto *II = dyn_cast<IntrinsicInst>(&CB);
      II && II->getIntrinsicID() == Intrinsic::alloc_token_id) {
    auto *MDV = cast<MetadataAsValue>(II->getArgOperand(0));
    Ret = cast<MDNode>(MDV->getMetadata());
    // If the intrinsic has an empty MDNode, type inference failed.
    if (Ret->getNumOperands() == 0)
      return nullptr;
  } else {
    Ret = CB.getMetadata(LLVMContext::MD_alloc_token);
    if (!Ret)
      return nullptr;
  }
  assert((Ret->getNumOperands() == 2 || Ret->getNumOperands() == 3) &&
         "bad !alloc_token");
  assert(isa<MDString>(Ret->getOperand(0)));
  assert(isa<ConstantAsMetadata>(Ret->getOperand(1)));
  assert(Ret->getNumOperands() == 2 || isa<MDString>(Ret->getOperand(2)));
  return Ret;
}

bool containsPointer(const MDNode *MD) {
  ConstantAsMetadata *C = cast<ConstantAsMetadata>(MD->getOperand(1));
  auto *CI = cast<ConstantInt>(C->getValue());
  return CI->getValue().getBoolValue();
}

class ModeBase {
public:
  explicit ModeBase(const IntegerType &TokenTy, uint64_t MaxTokens)
      : MaxTokens(MaxTokens ? MaxTokens : TokenTy.getBitMask()) {
    assert(MaxTokens <= TokenTy.getBitMask());
  }

protected:
  uint64_t boundedToken(uint64_t Val) const {
    assert(MaxTokens != 0);
    return Val % MaxTokens;
  }

  const uint64_t MaxTokens;
};

/// Implementation for TokenMode::Increment.
class IncrementMode : public ModeBase {
public:
  using ModeBase::ModeBase;

  uint64_t operator()(const CallBase &CB, OptimizationRemarkEmitter &) {
    return boundedToken(Counter++);
  }

private:
  uint64_t Counter = 0;
};

/// Implementation for TokenMode::Random.
class RandomMode : public ModeBase {
public:
  RandomMode(const IntegerType &TokenTy, uint64_t MaxTokens,
             std::unique_ptr<RandomNumberGenerator> RNG)
      : ModeBase(TokenTy, MaxTokens), RNG(std::move(RNG)) {}
  uint64_t operator()(const CallBase &CB, OptimizationRemarkEmitter &) {
    return boundedToken((*RNG)());
  }

private:
  std::unique_ptr<RandomNumberGenerator> RNG;
};

/// Implementation for TokenMode::TypeHash. The implementation ensures
/// hashes are stable across different compiler invocations. Uses SipHash as the
/// hash function.
class TypeHashMode : public ModeBase {
public:
  TypeHashMode(const IntegerType &TokenTy, uint64_t MaxTokens,
               uint64_t Fallback)
      : ModeBase(TokenTy, MaxTokens), Fallback(Fallback) {}

  uint64_t operator()(const CallBase &CB, OptimizationRemarkEmitter &ORE) {

    if (MDNode *N = getAllocTokenMetadata(CB)) {
      MDString *S = cast<MDString>(N->getOperand(0));
      AllocTokenMetadata Metadata{S->getString(), containsPointer(N)};
      if (auto Token = getAllocToken(TokenMode::TypeHash, Metadata, MaxTokens))
        return *Token;
    }
    // Fallback.
    remarkNoMetadata(CB, ORE);
    return Fallback;
  }

protected:
  /// Remark that there was no precise type information.
  static void remarkNoMetadata(const CallBase &CB,
                               OptimizationRemarkEmitter &ORE) {
    ORE.emit([&] {
      ore::NV FuncNV("Function", CB.getParent()->getParent());
      const Function *Callee = CB.getCalledFunction();
      ore::NV CalleeNV("Callee", Callee ? Callee->getName() : "<unknown>");
      return OptimizationRemark(DEBUG_TYPE, "NoAllocToken", &CB)
             << "Call to '" << CalleeNV << "' in '" << FuncNV
             << "' without source-level type token";
    });
  }

  const uint64_t Fallback;
};

/// Implementation for TokenMode::TypeHashPointerSplit.
class TypeHashPointerSplitMode : public TypeHashMode {
public:
  using TypeHashMode::TypeHashMode;

  uint64_t operator()(const CallBase &CB, OptimizationRemarkEmitter &ORE) {
    if (MDNode *N = getAllocTokenMetadata(CB)) {
      MDString *S = cast<MDString>(N->getOperand(0));
      AllocTokenMetadata Metadata{S->getString(), containsPointer(N)};
      if (auto Token = getAllocToken(TokenMode::TypeHashPointerSplit, Metadata,
                                     MaxTokens))
        return *Token;
    }
    // Pick the fallback token, which by default is 0, meaning it'll fall into
    // the pointer-less bucket. Override by setting -alloc-token-fallback if
    // that is the wrong choice.
    remarkNoMetadata(CB, ORE);
    return Fallback;
  }
};

/// Implementation for TokenMode::TypeFuncHash and
/// TokenMode::TypeFuncHashPointerSplit.
class TypeFuncHashMode : public TypeHashMode {
public:
  TypeFuncHashMode(const IntegerType &TokenTy, uint64_t MaxTokens,
                   uint64_t Fallback, TokenMode Mode)
      : TypeHashMode(TokenTy, MaxTokens, Fallback), Mode(Mode) {}

  uint64_t operator()(const CallBase &CB, OptimizationRemarkEmitter &ORE) {
    MDNode *N = getAllocTokenMetadata(CB);
    if (!N) {
      remarkNoMetadata(CB, ORE);
      return Fallback;
    }
    // Generated for another mode, whose tokens may already be in the module.
    if (N->getNumOperands() != 3) {
      CB.getContext().emitError(
          &CB, "!alloc_token without function name is incompatible with mode " +
                   getAllocTokenModeAsString(Mode));
      return Fallback;
    }
    AllocTokenMetadata Metadata{cast<MDString>(N->getOperand(0))->getString(),
                                containsPointer(N),
                                cast<MDString>(N->getOperand(2))->getString()};
    if (Metadata.TypeName.empty())
      remarkNoMetadata(CB, ORE);
    return *getAllocToken(Mode, Metadata, MaxTokens);
  }

private:
  const TokenMode Mode;
};

// Apply opt overrides and module flags.
static AllocTokenOptions resolveOptions(const InstrumentationOptions &CLOpts,
                                        AllocTokenOptions Opts,
                                        const Module &M) {
  auto IntModuleFlagOrNull = [&](StringRef Key) {
    return mdconst::extract_or_null<ConstantInt>(M.getModuleFlag(Key));
  };

  if (auto *S = dyn_cast_or_null<MDString>(M.getModuleFlag("alloc-token-mode")))
    if (auto Mode = getAllocTokenModeFromString(S->getString()))
      Opts.Mode = *Mode;
  if (auto *Val = IntModuleFlagOrNull("alloc-token-max"))
    Opts.MaxTokens = Val->getZExtValue();
  if (auto *Val = IntModuleFlagOrNull("alloc-token-fast-abi"))
    Opts.FastABI |= Val->isOne();
  if (auto *Val = IntModuleFlagOrNull("alloc-token-extended"))
    Opts.Extended |= Val->isOne();

  // Allow overriding options from command line options.
  Opts.MaxTokens = CLOpts.alloc_token_max.value_or(Opts.MaxTokens);
  Opts.FastABI = valueOr(CLOpts.alloc_token_fast_abi, Opts.FastABI);
  Opts.Extended = valueOr(CLOpts.alloc_token_extended, Opts.Extended);

  return Opts;
}

class AllocToken {
public:
  AllocToken(const InstrumentationOptions &CLOpts, AllocTokenOptions Opts,
             Module &M, ModuleAnalysisManager &MAM)
      : CLOpts(CLOpts), Options(resolveOptions(CLOpts, std::move(Opts), M)),
        Mod(M),
        FAM(MAM.getResult<FunctionAnalysisManagerModuleProxy>(M).getManager()),
        Mode(IncrementMode(*IntPtrTy, Options.MaxTokens)) {
    switch (Options.Mode) {
    case TokenMode::Increment:
      break;
    case TokenMode::Random:
      Mode.emplace<RandomMode>(*IntPtrTy, Options.MaxTokens,
                               M.createRNG(DEBUG_TYPE));
      break;
    case TokenMode::TypeHash:
      Mode.emplace<TypeHashMode>(*IntPtrTy, Options.MaxTokens,
                                 CLOpts.alloc_token_fallback);
      break;
    case TokenMode::TypeHashPointerSplit:
      Mode.emplace<TypeHashPointerSplitMode>(*IntPtrTy, Options.MaxTokens,
                                             CLOpts.alloc_token_fallback);
      break;
    case TokenMode::TypeFuncHash:
    case TokenMode::TypeFuncHashPointerSplit:
      Mode.emplace<TypeFuncHashMode>(*IntPtrTy, Options.MaxTokens,
                                     CLOpts.alloc_token_fallback, Options.Mode);
      break;
    }
    if (NamedMDNode *Enabled = M.getNamedMetadata(AllocationTokenEnabledMD))
      for (const MDNode *Node : Enabled->operands())
        if (Node && Node->getNumOperands() == 1)
          if (const auto *CU =
                  dyn_cast_or_null<DICompileUnit>(Node->getOperand(0)))
            EnabledCompileUnits.insert(CU);
    if (NamedMDNode *Records = M.getNamedMetadata(AllocationTokenRecordsMD))
      for (MDNode *Node : Records->operands())
        if (Node)
          AllocationSites.insert(Node);
  }

  bool instrumentFunction(Function &F);

private:
  /// Returns the LibFunc (or NotLibFunc) if this call should be instrumented.
  std::optional<LibFunc>
  shouldInstrumentCall(const CallBase &CB, const TargetLibraryInfo &TLI) const;

  /// Returns true for functions that are eligible for instrumentation.
  bool isInstrumentableLibFunc(LibFunc Func, const CallBase &CB) const;

  /// Returns true for isAllocationFn() functions that we should ignore.
  static bool ignoreInstrumentableLibFunc(LibFunc Func);

  /// Replace a call/invoke with a call/invoke to the allocation function
  /// with token ID.
  bool replaceAllocationCall(CallBase *CB, LibFunc Func,
                             OptimizationRemarkEmitter &ORE,
                             const TargetLibraryInfo &TLI);

  /// Generate once and record only when the consumer can use the token.
  uint64_t generateAndRecordToken(const CallBase &CB,
                                  OptimizationRemarkEmitter &ORE,
                                  function_ref<bool(uint64_t)> Prepare);

  void recordAllocationSite(const CallBase &CB, uint64_t TokenID);

  uint64_t getMaxTokens() const {
    return Options.MaxTokens ? Options.MaxTokens : IntPtrTy->getBitMask();
  }

  /// Return replacement function for a LibFunc that takes a token ID.
  FunctionCallee getTokenAllocFunction(const CallBase &CB, uint64_t TokenID,
                                       LibFunc OriginalFunc);

  /// Lower alloc_token_* intrinsics.
  void replaceIntrinsicInst(IntrinsicInst *II, OptimizationRemarkEmitter &ORE);

  /// Return the token ID from metadata in the call.
  uint64_t getToken(const CallBase &CB, OptimizationRemarkEmitter &ORE) {
    return std::visit([&](auto &&Mode) { return Mode(CB, ORE); }, Mode);
  }

  const InstrumentationOptions &CLOpts;
  const AllocTokenOptions Options;
  Module &Mod;
  IntegerType *IntPtrTy = Mod.getDataLayout().getIntPtrType(Mod.getContext());
  FunctionAnalysisManager &FAM;
  SmallPtrSet<const DICompileUnit *, 4> EnabledCompileUnits;
  // Uniqued metadata nodes deduplicate complete records, not token IDs.
  SmallPtrSet<MDNode *, 16> AllocationSites;
  // Cache for replacement functions.
  DenseMap<std::pair<LibFunc, uint64_t>, FunctionCallee> TokenAllocFunctions;
  // Selected mode.
  std::variant<IncrementMode, RandomMode, TypeHashMode,
               TypeHashPointerSplitMode, TypeFuncHashMode>
      Mode;
};

bool AllocToken::instrumentFunction(Function &F) {
  // Do not apply any instrumentation for naked functions.
  if (F.hasFnAttribute(Attribute::Naked))
    return false;
  // Don't touch available_externally functions, their actual body is elsewhere.
  if (F.getLinkage() == GlobalValue::AvailableExternallyLinkage)
    return false;

  SmallVector<std::pair<CallBase *, LibFunc>, 4> AllocCalls;
  SmallVector<IntrinsicInst *, 4> IntrinsicInsts;

  // Only instrument functions that have the sanitize_alloc_token attribute.
  const bool InstrumentFunction =
      F.hasFnAttribute(Attribute::SanitizeAllocToken) &&
      !F.hasFnAttribute(Attribute::DisableSanitizerInstrumentation);

  // Get TLI only when required.
  const TargetLibraryInfo *TLI =
      InstrumentFunction ? &FAM.getResult<TargetLibraryAnalysis>(F) : nullptr;

  bool StrippedMetadata = false;

  // Collect all allocation calls to avoid iterator invalidation.
  for (Instruction &I : instructions(F)) {
    // Collect all alloc_token_* intrinsics.
    if (auto *II = dyn_cast<IntrinsicInst>(&I);
        II && II->getIntrinsicID() == Intrinsic::alloc_token_id) {
      IntrinsicInsts.emplace_back(II);
      continue;
    }

    auto *CB = dyn_cast<CallBase>(&I);
    if (!CB)
      continue;
    if (InstrumentFunction) {
      if (std::optional<LibFunc> Func = shouldInstrumentCall(*CB, *TLI)) {
        AllocCalls.emplace_back(CB, Func.value());
        continue;
      }
    }
    if (CB->getMetadata(LLVMContext::MD_dbg_alloc_token_type)) {
      CB->setMetadata(LLVMContext::MD_dbg_alloc_token_type, nullptr);
      StrippedMetadata = true;
    }
  }

  // Return early to avoid unnecessarily instantiating the ORE.
  if (AllocCalls.empty() && IntrinsicInsts.empty())
    return StrippedMetadata;

  auto &ORE = FAM.getResult<OptimizationRemarkEmitterAnalysis>(F);
  bool Modified = false;

  for (auto &[CB, Func] : AllocCalls) {
    bool HadTypeMD =
        CB->getMetadata(LLVMContext::MD_dbg_alloc_token_type) != nullptr;
    if (replaceAllocationCall(CB, Func, ORE, *TLI))
      Modified = true;
    else if (HadTypeMD)
      StrippedMetadata = true;
  }

  for (auto *II : IntrinsicInsts) {
    replaceIntrinsicInst(II, ORE);
    Modified = true;
  }

  if (Modified)
    NumFunctionsModified++;

  return Modified || StrippedMetadata;
}

std::optional<LibFunc>
AllocToken::shouldInstrumentCall(const CallBase &CB,
                                 const TargetLibraryInfo &TLI) const {
  const Function *Callee = CB.getCalledFunction();
  if (!Callee)
    return std::nullopt;

  // Ignore nobuiltin of the CallBase, so that we can cover nobuiltin libcalls
  // if requested via isInstrumentableLibFunc(). Note that isAllocationFn() is
  // returning false for nobuiltin calls.
  LibFunc Func = TLI.getLibFunc(*Callee);
  if (Func != NotLibFunc) {
    if (isInstrumentableLibFunc(Func, CB))
      return Func;
  } else if (Options.Extended && CB.getMetadata(LLVMContext::MD_alloc_token)) {
    return NotLibFunc;
  }

  return std::nullopt;
}

bool AllocToken::isInstrumentableLibFunc(LibFunc Func,
                                         const CallBase &CB) const {
  if (ignoreInstrumentableLibFunc(Func))
    return false;

  if (isAllocationFn(&CB))
    return true;

  switch (Func) {
  // These libfuncs don't return normal pointers, and are therefore not handled
  // by isAllocationFn().
  case LibFunc_posix_memalign:
  case LibFunc_size_returning_new:
  case LibFunc_size_returning_new_hot_cold:
  case LibFunc_size_returning_new_aligned:
  case LibFunc_size_returning_new_aligned_hot_cold:
    return true;

  // See the comment on -alloc-token-cover-replaceable-new.
  case LibFunc_Znwj:
  case LibFunc_ZnwjRKSt9nothrow_t:
  case LibFunc_ZnwjSt11align_val_t:
  case LibFunc_ZnwjSt11align_val_tRKSt9nothrow_t:
  case LibFunc_Znwm:
  case LibFunc_Znwm12__hot_cold_t:
  case LibFunc_ZnwmRKSt9nothrow_t:
  case LibFunc_ZnwmRKSt9nothrow_t12__hot_cold_t:
  case LibFunc_ZnwmSt11align_val_t:
  case LibFunc_ZnwmSt11align_val_t12__hot_cold_t:
  case LibFunc_ZnwmSt11align_val_tRKSt9nothrow_t:
  case LibFunc_ZnwmSt11align_val_tRKSt9nothrow_t12__hot_cold_t:
  case LibFunc_Znaj:
  case LibFunc_ZnajRKSt9nothrow_t:
  case LibFunc_ZnajSt11align_val_t:
  case LibFunc_ZnajSt11align_val_tRKSt9nothrow_t:
  case LibFunc_Znam:
  case LibFunc_Znam12__hot_cold_t:
  case LibFunc_ZnamRKSt9nothrow_t:
  case LibFunc_ZnamRKSt9nothrow_t12__hot_cold_t:
  case LibFunc_ZnamSt11align_val_t:
  case LibFunc_ZnamSt11align_val_t12__hot_cold_t:
  case LibFunc_ZnamSt11align_val_tRKSt9nothrow_t:
  case LibFunc_ZnamSt11align_val_tRKSt9nothrow_t12__hot_cold_t:
  case LibFunc_msvc_new_int:
  case LibFunc_msvc_new_int_nothrow:
  case LibFunc_msvc_new_longlong:
  case LibFunc_msvc_new_longlong_nothrow:
  case LibFunc_msvc_new_array_int:
  case LibFunc_msvc_new_array_int_nothrow:
  case LibFunc_msvc_new_array_longlong:
  case LibFunc_msvc_new_array_longlong_nothrow:
    return CLOpts.alloc_token_cover_replaceable_new;

  default:
    return false;
  }
}

bool AllocToken::ignoreInstrumentableLibFunc(LibFunc Func) {
  switch (Func) {
  case LibFunc_strdup:
  case LibFunc_dunder_strdup:
  case LibFunc_strndup:
  case LibFunc_dunder_strndup:
    return true;
  default:
    return false;
  }
}

uint64_t
AllocToken::generateAndRecordToken(const CallBase &CB,
                                   OptimizationRemarkEmitter &ORE,
                                   function_ref<bool(uint64_t)> Prepare) {
  uint64_t TokenID = getToken(CB, ORE);
  if (Prepare(TokenID))
    recordAllocationSite(CB, TokenID);
  return TokenID;
}

void AllocToken::recordAllocationSite(const CallBase &CB, uint64_t TokenID) {
  const DISubprogram *SP = CB.getFunction()->getSubprogram();
  if (!SP || !SP->getUnit() ||
      SP->getUnit()->getEmissionKind() != DICompileUnit::FullDebug ||
      !EnabledCompileUnits.contains(SP->getUnit()))
    return;

  const bool IsTypeOnlyMode = Options.Mode == TokenMode::TypeHash ||
                              Options.Mode == TokenMode::TypeHashPointerSplit;
  const bool IsFuncMode = Options.Mode == TokenMode::TypeFuncHash ||
                          Options.Mode == TokenMode::TypeFuncHashPointerSplit;

  StringRef TypeName, FunctionName;
  if (auto *MD = getAllocTokenMetadata(CB)) {
    TypeName = cast<MDString>(MD->getOperand(0))->getString();
    if (IsFuncMode && MD->getNumOperands() == 3)
      FunctionName = cast<MDString>(MD->getOperand(2))->getString();
  }

  DIType *AllocatedType = TypeName.empty()
                              ? nullptr
                              : dyn_cast_or_null<DIType>(CB.getMetadata(
                                    LLVMContext::MD_dbg_alloc_token_type));
  // In type-only modes, when type inference succeeded, the token depends only
  // on the type. Omit per-site locations so repeated allocations of the same
  // type share a single CU-owned mapping.
  DILocation *Loc =
      (IsTypeOnlyMode && !TypeName.empty()) ? nullptr : CB.getDebugLoc().get();

  MDNode *Record = AllocationTokenDebugRecord::get(
      SP->getUnit(), TokenID, Options.Mode, getMaxTokens(), TypeName,
      FunctionName, Loc, AllocatedType);
  if (AllocationSites.insert(Record).second)
    Mod.getOrInsertNamedMetadata(AllocationTokenRecordsMD)->addOperand(Record);
}

bool AllocToken::replaceAllocationCall(CallBase *CB, LibFunc Func,
                                       OptimizationRemarkEmitter &ORE,
                                       const TargetLibraryInfo &TLI) {
  FunctionCallee TokenAlloc;
  // Preparing the replacement may fail. Still generate the token, preserving
  // Increment/Random sequences, but record only values instrumentation uses.
  uint64_t TokenID = generateAndRecordToken(*CB, ORE, [&](uint64_t Token) {
    TokenAlloc = getTokenAllocFunction(*CB, Token, Func);
    return bool(TokenAlloc);
  });
  if (!TokenAlloc) {
    CB->setMetadata(LLVMContext::MD_dbg_alloc_token_type, nullptr);
    return false;
  }
  NumAllocationsInstrumented++;

  if (Options.FastABI) {
    assert(TokenAlloc.getFunctionType()->getNumParams() == CB->arg_size());
    CB->setCalledFunction(TokenAlloc);
    CB->setMetadata(LLVMContext::MD_dbg_alloc_token_type, nullptr);
    return true;
  }

  IRBuilder<> IRB(CB);
  // Original args.
  SmallVector<Value *, 4> NewArgs{CB->args()};
  // Add token ID, truncated to IntPtrTy width.
  NewArgs.push_back(ConstantInt::get(IntPtrTy, TokenID));
  assert(TokenAlloc.getFunctionType()->getNumParams() == NewArgs.size());

  SmallVector<OperandBundleDef, 2> Bundles;
  CB->getOperandBundlesAsDefs(Bundles);

  // Preserve invoke vs call semantics for exception handling.
  CallBase *NewCall;
  if (auto *II = dyn_cast<InvokeInst>(CB)) {
    NewCall = IRB.CreateInvoke(TokenAlloc, II->getNormalDest(),
                               II->getUnwindDest(), NewArgs, Bundles);
  } else {
    NewCall = IRB.CreateCall(TokenAlloc, NewArgs, Bundles);
    cast<CallInst>(NewCall)->setTailCall(CB->isTailCall());
  }
  NewCall->setCallingConv(CB->getCallingConv());
  NewCall->copyMetadata(*CB);
  NewCall->setMetadata(LLVMContext::MD_dbg_alloc_token_type, nullptr);
  NewCall->setAttributes(CB->getAttributes());

  // Replace all uses and delete the old call.
  CB->replaceAllUsesWith(NewCall);
  CB->eraseFromParent();
  return true;
}

FunctionCallee AllocToken::getTokenAllocFunction(const CallBase &CB,
                                                 uint64_t TokenID,
                                                 LibFunc OriginalFunc) {
  std::optional<std::pair<LibFunc, uint64_t>> Key;
  if (OriginalFunc != NotLibFunc) {
    Key = std::make_pair(OriginalFunc, Options.FastABI ? TokenID : 0);
    auto It = TokenAllocFunctions.find(*Key);
    if (It != TokenAllocFunctions.end())
      return It->second;
  }

  const Function *Callee = CB.getCalledFunction();
  if (!Callee)
    return FunctionCallee();
  const FunctionType *OldFTy = Callee->getFunctionType();
  if (OldFTy->isVarArg())
    return FunctionCallee();
  // Copy params, and append token ID type.
  Type *RetTy = OldFTy->getReturnType();
  SmallVector<Type *, 4> NewParams{OldFTy->params()};
  std::string TokenAllocName = CLOpts.alloc_token_prefix.str();
  if (Options.FastABI)
    TokenAllocName += utostr(TokenID) + "_";
  else
    NewParams.push_back(IntPtrTy); // token ID
  TokenAllocName += Callee->getName();
  FunctionType *NewFTy = FunctionType::get(RetTy, NewParams, false);
  AttributeList NewAttrs = Callee->getAttributes();
  FunctionCallee TokenAlloc =
      Mod.getOrInsertFunction(TokenAllocName, NewFTy, NewAttrs);

  if (Key.has_value())
    TokenAllocFunctions[*Key] = TokenAlloc;
  return TokenAlloc;
}

void AllocToken::replaceIntrinsicInst(IntrinsicInst *II,
                                      OptimizationRemarkEmitter &ORE) {
  assert(II->getIntrinsicID() == Intrinsic::alloc_token_id);

  uint64_t TokenID =
      generateAndRecordToken(*II, ORE, [](uint64_t) { return true; });
  Value *V = ConstantInt::get(IntPtrTy, TokenID);
  II->replaceAllUsesWith(V);
  II->eraseFromParent();
}

} // namespace

AllocTokenPass::AllocTokenPass(AllocTokenOptions Opts)
    : Options(std::move(Opts)) {}

PreservedAnalyses AllocTokenPass::run(Module &M, ModuleAnalysisManager &MAM) {
  const InstrumentationOptions &CLOpts = getInstrumentationOptions(M);
  AllocToken Pass(CLOpts, Options, M, MAM);
  FunctionAnalysisManager &FAM =
      MAM.getResult<FunctionAnalysisManagerModuleProxy>(M).getManager();
  bool Modified = false;

  for (Function &F : M) {
    if (F.empty())
      continue; // declaration
    if (Pass.instrumentFunction(F)) {
      FAM.invalidate(F, PreservedAnalyses::none().preserveSet<CFGAnalyses>());
      Modified = true;
    }
  }

  if (!Modified)
    return PreservedAnalyses::all();

  PreservedAnalyses PA;
  PA.preserve<FunctionAnalysisManagerModuleProxy>();
  PA.preserveSet<AllAnalysesOn<Function>>();
  return PA;
}
