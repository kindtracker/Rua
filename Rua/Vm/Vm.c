#include "Vm.h"

#include <limits.h>
#include <math.h>

const char *FileName = "<Anonymous>";
int Row = 1;

static RegisterType VmNil(void) {
  RegisterType Value = {0};
  Value.Kind = RegisterNil;
  return Value;
}

static RegisterType VmBoolean(int Boolean) {
  RegisterType Value = {0};
  Value.Kind = RegisterBoolean;
  Value.Value.Boolean = Boolean != 0;
  return Value;
}

static RegisterType VmNumber(double Number) {
  RegisterType Value = {0};
  Value.Kind = RegisterNumber;
  Value.Value.Number = Number;
  return Value;
}

static RegisterType VmString(char *String) {
  RegisterType Value = {0};
  Value.Kind = RegisterString;
  Value.Value.String = String;
  return Value;
}

static RegisterType VmTable(void) {
  RegisterType Value = {0};
  Value.Kind = RegisterTable;
  Value.Value.Table = calloc(1, sizeof(Table));

  if (Value.Value.Table == NULL) {
    Crash("Failed to allocate table");
  }

  return Value;
}

static double VmToNumber(RegisterType Value) {
  if (Value.Kind == RegisterNumber) {
    return Value.Value.Number;
  } else if (Value.Kind == RegisterBoolean) {
    return Value.Value.Boolean ? 1.0 : 0.0;
  } else if (Value.Kind == RegisterString) {
    char *End = NULL;
    double Number = strtod(Value.Value.String, &End);

    if (End != Value.Value.String && *End == '\0') {
      return Number;
    }
  }

  Crash("Expected a number");
}

static int VmIsTruthy(RegisterType Value) {
  if (Value.Kind == RegisterNil) {
    return 0;
  }

  if (Value.Kind == RegisterBoolean) {
    return Value.Value.Boolean;
  }

  return 1;
}

static int VmValuesEqual(RegisterType A, RegisterType B) {
  if (A.Kind != B.Kind) {
    return 0;
  }

  switch (A.Kind) {
  case RegisterNil:
    return 1;

  case RegisterBoolean:
    return A.Value.Boolean == B.Value.Boolean;

  case RegisterNumber:
    return A.Value.Number == B.Value.Number;

  case RegisterString:
    return strcmp(A.Value.String, B.Value.String) == 0;

  case RegisterTable:
    return A.Value.Table == B.Value.Table;
  }

  return 0;
}

static char *VmValueToString(RegisterType Value) {
  char Buffer[128];

  switch (Value.Kind) {
  case RegisterNil:
    return "nil";

  case RegisterBoolean:
    return Value.Value.Boolean ? "true" : "false";

  case RegisterNumber:
    snprintf(Buffer, sizeof(Buffer), "%.15g", Value.Value.Number);
    return strdup(Buffer);

  case RegisterString:
    return Value.Value.String;

  case RegisterTable:
    snprintf(Buffer, sizeof(Buffer), "table: %p", (void *)Value.Value.Table);
    return strdup(Buffer);
  }

  return "nil";
}

static void VmStackPush(RegisterType **Stack, size_t *Count, size_t *Capacity,
                        RegisterType Value) {
  if (*Count >= *Capacity) {
    size_t NewCapacity = *Capacity == 0 ? 16 : *Capacity * 2;

    RegisterType *NewStack =
        realloc(*Stack, NewCapacity * sizeof(RegisterType));

    if (NewStack == NULL) {
      Crash("Failed to allocate stack");
    }

    *Stack = NewStack;
    *Capacity = NewCapacity;
  }

  (*Stack)[(*Count)++] = Value;
}

static RegisterType VmStackPop(RegisterType *Stack, size_t *Count) {
  if (*Count == 0) {
    Crash("Stack underflow");
  }

  return Stack[--(*Count)];
}

static void VmPush(State *Vm, uint32_t StackId, RegisterType Value) {
  if (StackId == 1) {
    VmStackPush(&Vm->DataStack, &Vm->DataStackCount, &Vm->DataStackCapacity,
                Value);
    return;
  }

  if (StackId == 2) {
    VmStackPush(&Vm->CallStack, &Vm->CallStackCount, &Vm->CallStackCapacity,
                Value);
    return;
  }

  Crash("Invalid stack ID: %u", StackId);
}

static RegisterType VmPop(State *Vm, uint32_t StackId) {
  if (StackId == 1) {
    return VmStackPop(Vm->DataStack, &Vm->DataStackCount);
  }

  if (StackId == 2) {
    return VmStackPop(Vm->CallStack, &Vm->CallStackCount);
  }

  Crash("Invalid Stack Id: %u", StackId);
  return VmNil();
}

int VmReadUint8(State *Vm, uint8_t *Result) {
  if (Vm->Cursor >= Vm->BytecodeSize) {
    Crash("Unexpected end of bytecode");
  }

  *Result = Vm->Bytecode[Vm->Cursor++];
  return RuaOk;
}

int VmReadUint16(State *Vm, uint16_t *Result) {
  uint8_t A;
  uint8_t B;

  VmReadUint8(Vm, &A);
  VmReadUint8(Vm, &B);

  *Result = (uint16_t)(A | ((uint16_t)B << 8));
  return RuaOk;
}

int VmReadUint32(State *Vm, uint32_t *Result) {
  uint8_t A;
  uint8_t B;
  uint8_t C;
  uint8_t D;

  VmReadUint8(Vm, &A);
  VmReadUint8(Vm, &B);
  VmReadUint8(Vm, &C);
  VmReadUint8(Vm, &D);

  *Result = (uint32_t)A | ((uint32_t)B << 8) | ((uint32_t)C << 16) |
            ((uint32_t)D << 24);

  return RuaOk;
}

int VmReadFloat32(State *Vm, float *Result) {
  uint32_t Bits;

  VmReadUint32(Vm, &Bits);
  memcpy(Result, &Bits, sizeof(float));

  return RuaOk;
}

int VmReadConstant(State *Vm, char **Result) {
  uint32_t Id;

  VmReadUint32(Vm, &Id);

  if (Id >= Vm->ConstantCount) {
    Crash("Invalid constant index: %u", Id);
  }

  *Result = Vm->Constants[Id];
  return RuaOk;
}

static size_t VmInstructionSize(uint8_t Opcode) {
  switch (Opcode) {
  case OpLoadConstant:
    return 7;

  case OpLoadNumber:
    return 7;

  case OpLoadBoolean:
    return 4;

  case OpLoadNil:
  case OpLoadTable:
  case OpCall:
  case OpJumpAlwaysRegister:
  case OpBitwiseNot:
  case OpNegate:
  case OpLength:
  case OpNot:
    return 3;

  case OpDeclarationFunction:
    return 9;

  case OpDeclarationVariable:
    return 7;

  case OpIndex:
    return 7;

  case OpNewIndex:
    return 7;

  case OpPush:
  case OpPop:
    return 7;

  case OpMove:
    return 5;

  case OpJumpTrue:
  case OpJumpFalse:
    return 7;

  case OpJumpAlways:
    return 5;

  case OpGetPc:
    return 7;

  case OpFile:
    return 5;

  case OpRow:
    return 5;

  case OpAdd:
  case OpSubtract:
  case OpMultiply:
  case OpDivide:
  case OpFloorDivide:
  case OpModulo:
  case OpPower:
  case OpBitwiseAnd:
  case OpBitwiseOr:
  case OpBitwiseXor:
  case OpShiftLeft:
  case OpShiftRight:
  case OpConcatenate:
  case OpEqual:
  case OpNotEqual:
  case OpLessThan:
  case OpLessThanOrEqual:
  case OpGreaterThan:
  case OpGreaterThanOrEqual:
    return 7;
  }

  Crash("Unknown opcode while decoding: %u", Opcode);
  return 0;
}

static void VmBuildInstructionOffsets(State *Vm) {
  size_t Cursor = Vm->Cursor;
  uint32_t Count = 0;

  while (Cursor < Vm->BytecodeSize) {
    uint8_t Opcode = Vm->Bytecode[Cursor];
    size_t Size = VmInstructionSize(Opcode);

    if (Size > Vm->BytecodeSize - Cursor) {
      Crash("Truncated instruction at byte offset %zu", Cursor);
    }

    Cursor += Size;
    Count++;
  }

  Vm->InstructionOffsets = calloc((size_t)Count + 2, sizeof(size_t));

  if (Vm->InstructionOffsets == NULL) {
    Crash("Failed to allocate instruction offsets");
  }

  Vm->InstructionCount = Count;
  Cursor = Vm->Cursor;

  for (uint32_t Idx = 1; Idx <= Count; Idx++) {
    Vm->InstructionOffsets[Idx] = Cursor;

    uint8_t Opcode = Vm->Bytecode[Cursor];
    Cursor += VmInstructionSize(Opcode);
  }

  Vm->InstructionOffsets[Count + 1] = Cursor;
}

static void VmJump(State *Vm, uint32_t Destination) {
  if (Destination < 1 || Destination > Vm->InstructionCount + 1) {
    Crash("Invalid instruction destination: %u", Destination);
  }

  Vm->Pc = Destination;
}

static void VmRegisterFunction(State *Vm, const char *Name, uint32_t Pc) {
  for (size_t Idx = 0; Idx < Vm->FunctionCount; Idx++) {
    if (strcmp(Vm->Functions[Idx].Name, Name) == 0) {
      Vm->Functions[Idx].Pc = Pc;
      return;
    }
  }

  if (Vm->FunctionCount >= Vm->FunctionCapacity) {
    size_t NewCapacity =
        Vm->FunctionCapacity == 0 ? 8 : Vm->FunctionCapacity * 2;

    RuaFunction *NewFunctions =
        realloc(Vm->Functions, NewCapacity * sizeof(RuaFunction));

    if (NewFunctions == NULL) {
      Crash("Failed to allocate function registry");
    }

    Vm->Functions = NewFunctions;
    Vm->FunctionCapacity = NewCapacity;
  }

  Vm->Functions[Vm->FunctionCount].Name = strdup(Name);
  Vm->Functions[Vm->FunctionCount].Pc = Pc;
  Vm->FunctionCount++;
}

static uint32_t VmFindFunction(State *Vm, const char *Name) {
  for (size_t Idx = 0; Idx < Vm->FunctionCount; Idx++) {
    if (strcmp(Vm->Functions[Idx].Name, Name) == 0) {
      return Vm->Functions[Idx].Pc;
    }
  }

  Crash("Undefined function: %s", Name);
  return 0;
}

static int VmTableKeyEqual(RegisterType A, RegisterType B) {
  return VmValuesEqual(A, B);
}

static void VmTableSet(Table *TableValue, RegisterType Key,
                       RegisterType Value) {
  for (size_t Idx = 0; Idx < TableValue->Count; Idx++) {
    if (VmTableKeyEqual(TableValue->Entries[Idx].Key, Key)) {
      TableValue->Entries[Idx].Value = Value;
      return;
    }
  }

  if (TableValue->Count >= TableValue->Capacity) {
    size_t NewCapacity =
        TableValue->Capacity == 0 ? 8 : TableValue->Capacity * 2;

    TableEntry *NewEntries =
        realloc(TableValue->Entries, NewCapacity * sizeof(TableEntry));

    if (NewEntries == NULL) {
      Crash("Failed to allocate table entries");
    }

    TableValue->Entries = NewEntries;
    TableValue->Capacity = NewCapacity;
  }

  TableValue->Entries[TableValue->Count].Key = Key;
  TableValue->Entries[TableValue->Count].Value = Value;
  TableValue->Count++;
}

static RegisterType VmTableGet(Table *TableValue, RegisterType Key) {
  for (size_t Idx = 0; Idx < TableValue->Count; Idx++) {
    if (VmTableKeyEqual(TableValue->Entries[Idx].Key, Key)) {
      return TableValue->Entries[Idx].Value;
    }
  }

  return VmNil();
}

int VmLoad(State *Vm) {
  if (Vm->BytecodeSize < 8) {
    Crash("Invalid Rua file");
  }

  if (memcmp(Vm->Bytecode, "\177Rua", 4) != 0) {
    Crash("Invalid Rua file");
  }

  Vm->Cursor = 4;

  VmReadUint32(Vm, &Vm->ConstantCount);

  Vm->Constants =
      calloc(Vm->ConstantCount == 0 ? 1 : Vm->ConstantCount, sizeof(char *));

  if (Vm->Constants == NULL) {
    Crash("Failed to allocate constants");
  }

  for (uint32_t Idx = 0; Idx < Vm->ConstantCount; Idx++) {
    uint32_t Length;

    VmReadUint32(Vm, &Length);

    if (Length > Vm->BytecodeSize - Vm->Cursor) {
      Crash("Invalid constant length");
    }

    Vm->Constants[Idx] = malloc((size_t)Length + 1);

    if (Vm->Constants[Idx] == NULL) {
      Crash("Failed to allocate constant");
    }

    memcpy(Vm->Constants[Idx], &Vm->Bytecode[Vm->Cursor], Length);

    Vm->Constants[Idx][Length] = '\0';
    Vm->Cursor += Length;
  }

  Vm->Registers = calloc(RegisterCount, sizeof(RegisterType));

  if (Vm->Registers == NULL) {
    Crash("Failed to allocate registers");
  }

  VmBuildInstructionOffsets(Vm);

  Vm->Pc = 1;
  Vm->Running = 1;

  return RuaOk;
}

int VmRun(State *Vm) {
  while (Vm->Running && Vm->Pc <= Vm->InstructionCount) {
    uint32_t CurrentPc = Vm->Pc;

    Vm->Cursor = Vm->InstructionOffsets[CurrentPc];

    uint8_t Opcode;
    VmReadUint8(Vm, &Opcode);

    Vm->Pc++;

    switch (Opcode) {
    case OpLoadConstant: {
      char *Constant;
      uint16_t Destination;

      VmReadConstant(Vm, &Constant);
      VmReadUint16(Vm, &Destination);

      Vm->Registers[Destination] = VmString(Constant);
      break;
    }

    case OpLoadNumber: {
      float Number;
      uint16_t Destination;

      VmReadFloat32(Vm, &Number);
      VmReadUint16(Vm, &Destination);

      Vm->Registers[Destination] = VmNumber(Number);
      break;
    }

    case OpLoadBoolean: {
      uint8_t Boolean;
      uint16_t Destination;

      VmReadUint8(Vm, &Boolean);
      VmReadUint16(Vm, &Destination);

      Vm->Registers[Destination] = VmBoolean(Boolean);
      break;
    }

    case OpLoadNil: {
      uint16_t Destination;

      VmReadUint16(Vm, &Destination);
      Vm->Registers[Destination] = VmNil();
      break;
    }

    case OpLoadTable: {
      uint16_t Destination;

      VmReadUint16(Vm, &Destination);
      Vm->Registers[Destination] = VmTable();
      break;
    }

    case OpDeclarationFunction: {
      uint32_t FunctionPc;
      char *Name;

      VmReadUint32(Vm, &FunctionPc);
      VmReadConstant(Vm, &Name);

      if (FunctionPc < 1 || FunctionPc > Vm->InstructionCount + 1) {
        Crash("Invalid function instruction index: %u", FunctionPc);
      }

      VmRegisterFunction(Vm, Name, FunctionPc);
      break;
    }

    case OpDeclarationVariable: {
      uint16_t Register;
      char *Name;

      VmReadUint16(Vm, &Register);
      VmReadConstant(Vm, &Name);

      (void)Register;
      (void)Name;
      break;
    }

    case OpIndex: {
      uint16_t Source;
      uint16_t Key;
      uint16_t Destination;

      VmReadUint16(Vm, &Source);
      VmReadUint16(Vm, &Key);
      VmReadUint16(Vm, &Destination);

      RegisterType TableValue = Vm->Registers[Source];
      RegisterType KeyValue = Vm->Registers[Key];

      if (TableValue.Kind != RegisterTable) {
        Crash("Attempt to index a non-table value");
      }

      Vm->Registers[Destination] = VmTableGet(TableValue.Value.Table, KeyValue);
      break;
    }

    case OpNewIndex: {
      uint16_t Source;
      uint16_t Key;
      uint16_t Value;

      VmReadUint16(Vm, &Source);
      VmReadUint16(Vm, &Key);
      VmReadUint16(Vm, &Value);

      RegisterType TableValue = Vm->Registers[Source];

      if (TableValue.Kind != RegisterTable) {
        Crash("Attempt to assign an index on a non-table value");
      }

      VmTableSet(TableValue.Value.Table, Vm->Registers[Key],
                 Vm->Registers[Value]);
      break;
    }

    case OpPush: {
      float StackNumber;
      uint16_t Source;

      VmReadFloat32(Vm, &StackNumber);
      VmReadUint16(Vm, &Source);

      VmPush(Vm, (uint32_t)StackNumber, Vm->Registers[Source]);
      break;
    }

    case OpPop: {
      float StackNumber;
      uint16_t Destination;

      VmReadFloat32(Vm, &StackNumber);
      VmReadUint16(Vm, &Destination);

      Vm->Registers[Destination] = VmPop(Vm, (uint32_t)StackNumber);
      break;
    }

    case OpCall: {
      uint16_t FunctionRegister;

      VmReadUint16(Vm, &FunctionRegister);

      RegisterType Function = Vm->Registers[FunctionRegister];

      if (Function.Kind != RegisterString) {
        Crash("Expected a function name in Call");
      }

      uint32_t FunctionPc = VmFindFunction(Vm, Function.Value.String);

      VmJump(Vm, FunctionPc);
      break;
    }

    case OpMove: {
      uint16_t Source;
      uint16_t Destination;

      VmReadUint16(Vm, &Source);
      VmReadUint16(Vm, &Destination);

      Vm->Registers[Destination] = Vm->Registers[Source];
      break;
    }

    case OpJumpTrue:
    case OpJumpFalse: {
      uint16_t Source;
      uint32_t Destination;

      VmReadUint16(Vm, &Source);
      VmReadUint32(Vm, &Destination);

      int Truthy = VmIsTruthy(Vm->Registers[Source]);

      if ((Opcode == OpJumpTrue && Truthy) ||
          (Opcode == OpJumpFalse && !Truthy)) {
        VmJump(Vm, Destination);
      }

      break;
    }

    case OpJumpAlways: {
      uint32_t Destination;

      VmReadUint32(Vm, &Destination);
      VmJump(Vm, Destination);
      break;
    }

    case OpJumpAlwaysRegister: {
      uint16_t DestinationRegister;

      VmReadUint16(Vm, &DestinationRegister);

      RegisterType Destination = Vm->Registers[DestinationRegister];

      uint32_t Target = (uint32_t)VmToNumber(Destination);
      VmJump(Vm, Target);
      break;
    }

    case OpGetPc: {
      uint16_t Destination;
      float Offset;

      VmReadUint16(Vm, &Destination);
      VmReadFloat32(Vm, &Offset);

      Vm->Registers[Destination] = VmNumber((double)CurrentPc + Offset);
      break;
    }

    case OpFile: {
      char *Name;

      VmReadConstant(Vm, &Name);
      FileName = Name;
      break;
    }

    case OpRow: {
      float Number;

      VmReadFloat32(Vm, &Number);
      Row = (int)Number;
      break;
    }

    case OpAdd:
    case OpSubtract:
    case OpMultiply:
    case OpDivide:
    case OpFloorDivide:
    case OpModulo:
    case OpPower:
    case OpBitwiseAnd:
    case OpBitwiseOr:
    case OpBitwiseXor:
    case OpShiftLeft:
    case OpShiftRight:
    case OpConcatenate:
    case OpEqual:
    case OpNotEqual:
    case OpLessThan:
    case OpLessThanOrEqual:
    case OpGreaterThan:
    case OpGreaterThanOrEqual: {
      uint16_t LeftRegister;
      uint16_t RightRegister;
      uint16_t Destination;

      VmReadUint16(Vm, &LeftRegister);
      VmReadUint16(Vm, &RightRegister);
      VmReadUint16(Vm, &Destination);

      RegisterType Left = Vm->Registers[LeftRegister];
      RegisterType Right = Vm->Registers[RightRegister];
      RegisterType Result = VmNil();

      double A = VmToNumber(Left);
      double B = VmToNumber(Right);

      switch (Opcode) {
      case OpAdd:
        Result = VmNumber(A + B);
        break;

      case OpSubtract:
        Result = VmNumber(A - B);
        break;

      case OpMultiply:
        Result = VmNumber(A * B);
        break;

      case OpDivide:
        if (B == 0) {
          Crash("Division by zero");
        }

        Result = VmNumber(A / B);
        break;

      case OpFloorDivide:
        if (B == 0) {
          Crash("Division by zero");
        }

        Result = VmNumber(floor(A / B));
        break;

      case OpModulo:
        if (B == 0) {
          Crash("Modulo by zero");
        }

        Result = VmNumber(fmod(A, B));
        break;

      case OpPower:
        Result = VmNumber(pow(A, B));
        break;

      case OpBitwiseAnd:
        Result = VmNumber((int64_t)A & (int64_t)B);
        break;

      case OpBitwiseOr:
        Result = VmNumber((int64_t)A | (int64_t)B);
        break;

      case OpBitwiseXor:
        Result = VmNumber((int64_t)A ^ (int64_t)B);
        break;

      case OpShiftLeft:
        Result = VmNumber((int64_t)A << ((uint64_t)B & 63));
        break;

      case OpShiftRight:
        Result = VmNumber((int64_t)A >> ((uint64_t)B & 63));
        break;

      case OpConcatenate: {
        char *LeftString = VmValueToString(Left);
        char *RightString = VmValueToString(Right);

        size_t Length = strlen(LeftString) + strlen(RightString) + 1;

        char *Combined = malloc(Length);

        if (Combined == NULL) {
          Crash("Failed to allocate concatenated string");
        }

        strcpy(Combined, LeftString);
        strcat(Combined, RightString);

        Result = VmString(Combined);
        break;
      }

      case OpEqual:
        Result = VmBoolean(VmValuesEqual(Left, Right));
        break;

      case OpNotEqual:
        Result = VmBoolean(!VmValuesEqual(Left, Right));
        break;

      case OpLessThan:
        Result = VmBoolean(A < B);
        break;

      case OpLessThanOrEqual:
        Result = VmBoolean(A <= B);
        break;

      case OpGreaterThan:
        Result = VmBoolean(A > B);
        break;

      case OpGreaterThanOrEqual:
        Result = VmBoolean(A >= B);
        break;
      }

      Vm->Registers[Destination] = Result;
      break;
    }

    case OpBitwiseNot:
    case OpNegate:
    case OpLength:
    case OpNot: {
      uint16_t Source;
      uint16_t Destination;

      VmReadUint16(Vm, &Source);
      VmReadUint16(Vm, &Destination);

      RegisterType Value = Vm->Registers[Source];
      RegisterType Result = VmNil();

      switch (Opcode) {
      case OpBitwiseNot:
        Result = VmNumber(~(int64_t)VmToNumber(Value));
        break;

      case OpNegate:
        Result = VmNumber(-VmToNumber(Value));
        break;

      case OpLength:
        if (Value.Kind == RegisterString) {
          Result = VmNumber(strlen(Value.Value.String));
        } else if (Value.Kind == RegisterTable) {
          Result = VmNumber(Value.Value.Table->Count);
        } else {
          Crash("Length requires a string or table");
        }

        break;

      case OpNot:
        Result = VmBoolean(!VmIsTruthy(Value));
        break;
      }

      Vm->Registers[Destination] = Result;
      break;
    }

    default:
      Crash("Unknown opcode: %u", Opcode);
    }
  }

  return RuaOk;
}

void VmDestroy(State *Vm) {
  if (Vm->Constants != NULL) {
    for (uint32_t Idx = 0; Idx < Vm->ConstantCount; Idx++) {
      free(Vm->Constants[Idx]);
    }

    free(Vm->Constants);
  }

  if (Vm->Registers != NULL) {
    for (size_t Idx = 0; Idx < RegisterCount; Idx++) {
      RegisterType Value = Vm->Registers[Idx];

      if (Value.Kind == RegisterTable && Value.Value.Table != NULL) {
        free(Value.Value.Table->Entries);
        free(Value.Value.Table);
      } else if (Value.Kind == RegisterString) {
      }
    }

    free(Vm->Registers);
  }

  for (size_t Idx = 0; Idx < Vm->FunctionCount; Idx++) {
    free(Vm->Functions[Idx].Name);
  }

  free(Vm->Functions);
  free(Vm->InstructionOffsets);
  free(Vm->DataStack);
  free(Vm->CallStack);
}
