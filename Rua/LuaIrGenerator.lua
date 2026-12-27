--[[
  This file is part of Rua

  Rua, A multi-language compiler written entirely in Lua.
  Copyright (C) 2026 Kindtracker

  This program is free software: you can redistribute it and/or modify
  it under the terms of the GNU General Public License as published by
  the Free Software Foundation, either version 3 of the License, or
  any later version.

  This program is distributed in the hope that it will be useful,
  but WITHOUT ANY WARRANTY; without even the implied warranty of
  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
  GNU General Public License for more details.

  You should have received a copy of the GNU General Public License
  along with this program.  If not, see <http://www.gnu.org/licenses/>.
]]

local FFI = require("ffi")

local IrGenerator = {}
local LuaIrGenerator = {}
local BytecodeGenerator = {}
local Logger = _G.Logger

--[[
IrGenerator:
  Generate Function Call: Implemented
  Generate Variable Assignment: Implemented
  Generate Function Declaration: Implemented
  Generate Return: Implemented
  Generate Break: Implemented
  Generate If: Implemented
  Generate While: Implemented
  Generate Expression: Implemented
  Generate Binary Expression: Implemented
  Generate Unary Expression: Implemented
  Generate Identifier: Implemented
  Generate Number Literal: Implemented
  Generate String Literal: Implemented
  Generate Boolean Literal: Implemented
  Generate Nil Literal: Implemented
  Generate Anonymous Function: Not Implemented
  Generate Table Constructor: Not Implemented
  Generate Table Indexing: Not Implemented
  Generate Member Access: Not Implemented
]]

local Isa = {
  ["Load.Constant"] = {
    Opcode = 1,
    Arguments = {
      { Name = "Constant", Type = "Constant" },
      { Name = "Result", Type = "Register" },
    },
  },
  ["Load.Number"] = {
    Opcode = 2,
    Arguments = {
      { Name = "Number", Type = "Number" },
      { Name = "Result", Type = "Register" },
    },
  },
  ["Load.Boolean"] = {
    Opcode = 3,
    Arguments = {
      { Name = "Boolean", Type = "Boolean" },
      { Name = "Result", Type = "Register" },
    },
  },
  ["Load.Nil"] = {
    Opcode = 4,
    Arguments = {
      { Name = "Result", Type = "Register" },
    },
  },
  ["Load.Table"] = {
    Opcode = 5,
    Arguments = {
      { Name = "Result", Type = "Register" },
    },
  },
  ["Declaration.Function"] = {
    Opcode = 6,
    Arguments = {
      { Name = "Label", Type = "Label" },
      { Name = "Name", Type = "Constant" },
    },
  },
  ["Declaration.Variable"] = {
    Opcode = 7,
    Arguments = {
      { Name = "Variable", Type = "Register" },
      { Name = "Name", Type = "Constant" },
    },
  },
  ["Index"] = {
    Opcode = 8,
    Arguments = {
      { Name = "Source", Type = "Register" },
      { Name = "Key", Type = "Register" },
      { Name = "Result", Type = "Register" },
    },
  },
  ["NewIndex"] = {
    Opcode = 9,
    Arguments = {
      { Name = "Source", Type = "Register" },
      { Name = "Key", Type = "Register" },
      { Name = "Value", Type = "Register" },
    },
  },
  ["Push"] = {
    Opcode = 10,
    Arguments = {
      { Name = "Stack", Type = "Number" },
      { Name = "Source", Type = "Register" },
    },
  },
  ["Pop"] = {
    Opcode = 11,
    Arguments = {
      { Name = "Stack", Type = "Number" },
      { Name = "Result", Type = "Register" },
    },
  },
  ["Call"] = {
    Opcode = 12,
    Arguments = {
      { Name = "Function", Type = "Register" },
    },
  },
  ["Move"] = {
    Opcode = 13,
    Arguments = {
      { Name = "Source", Type = "Register" },
      { Name = "Destination", Type = "Register" },
    },
  },
  ["Jump.True"] = {
    Opcode = 14,
    Arguments = {
      { Name = "Source", Type = "Register" },
      { Name = "Destination", Type = "Label" },
    },
  },
  ["Jump.False"] = {
    Opcode = 15,
    Arguments = {
      { Name = "Source", Type = "Register" },
      { Name = "Destination", Type = "Label" },
    },
  },
  ["Jump.Always"] = {
    Opcode = 16,
    Arguments = {
      { Name = "Destination", Type = "Label" },
    },
  },
  ["Jump.Always.Register"] = {
    Opcode = 17,
    Arguments = {
      { Name = "Destination", Type = "Register" },
    },
  },
  ["Get.Pc"] = {
    Opcode = 18,
    Arguments = {
      { Name = "Destination", Type = "Register" },
      { Name = "Offset", Type = "Number" },
    },
  },
  ["Get.Function"] = {
    Opcode = 19,
    Arguments = {
      { Name = "Destination", Type = "Register" },
      { Name = "Offset", Type = "Number" },
    },
  },
  ["File"] = {
    Opcode = 20,
    Arguments = {
      { Name = "File", Type = "Constant" },
    },
  },
  ["Row"] = {
    Opcode = 21,
    Arguments = {
      { Name = "Value", Type = "Number" },
    },
  },
}

local OpcodeCount = 0
for _, _ in pairs(Isa) do
  OpcodeCount = OpcodeCount + 1
end

local BinaryOperations = {
  "Add",
  "Subtract",
  "Multiply",
  "Divide",
  "FloorDivide",
  "Modulo",
  "Power",
  "BitwiseAnd",
  "BitwiseOr",
  "BitwiseXor",
  "ShiftLeft",
  "ShiftRight",
  "Concatenate",
  "Equal",
  "NotEqual",
  "LessThan",
  "LessThanOrEqual",
  "GreaterThan",
  "GreaterThanOrEqual",
}

for Id, Name in ipairs(BinaryOperations) do
  OpcodeCount = OpcodeCount + 1

  Isa[Name] = {
    Opcode = OpcodeCount,
    Arguments = {
      { Name = "Left", Type = "Register" },
      { Name = "Right", Type = "Register" },
      { Name = "Result", Type = "Register" },
    },
  }
end

local UnaryOperations = {
  "BitwiseNot",
  "Negate",
  "Length",
  "Not",
}

for Id, Name in ipairs(UnaryOperations) do
  OpcodeCount = OpcodeCount + 1

  Isa[Name] = {
    Opcode = OpcodeCount,
    Arguments = {
      { Name = "Value", Type = "Register" },
      { Name = "Result", Type = "Register" },
    },
  }
end

function IrGenerator:Reset(State)
  IrGenerator.Program = {}
  IrGenerator.Constants = {}
  IrGenerator.Pc = 0
  IrGenerator.Label = 0
  IrGenerator.StartLabel = 1
  IrGenerator.Symbols = {}
  IrGenerator.Registers = {}
  IrGenerator.GlobalRegisters = {}
  IrGenerator.Scopes = {}
  IrGenerator.BodyStarts = {}
  IrGenerator.BodyEnds = {}

  IrGenerator.GlobalRegisterOffset = 32767
  IrGenerator.DataStack = 1
  IrGenerator.CallStack = 2

  IrGenerator.FunctionNamespace = 1
  IrGenerator.VariableNamespace = 2

  for Idx = 1, 256 do
    IrGenerator.Registers[Idx] = false
    IrGenerator.GlobalRegisters[Idx] = false
  end

  IrGenerator.Symbols[IrGenerator.FunctionNamespace] = 1
  IrGenerator.Symbols[IrGenerator.VariableNamespace] = 1

  State.Ir = {}
end

function IrGenerator:NewIr(State)
  local Ir = IrGenerator.Ir
  Ir[0] = IrGenerator.Label
  table.insert(IrGenerator.Program, Ir)

  IrGenerator.Ir = {}
end

function IrGenerator:AddConstant(Value)
  for Idx, Constant in pairs(IrGenerator.Constants) do
    if Constant == Value then
      return Idx
    end
  end

  local ConstantId = #IrGenerator.Constants + 1
  IrGenerator.Constants[ConstantId] = Value
  return ConstantId
end

function IrGenerator:AllocateRegister(State, Global)
  Global = Global or false

  local Registers = Global and IrGenerator.GlobalRegisters or IrGenerator.Registers

  for Register, Used in pairs(Registers) do
    if Used == false then
      Registers[Register] = true

      local Offest = 0

      if Global then
        Offest = IrGenerator.GlobalRegisterOffset
      end

      return Register + Offest
    end
  end
end

function IrGenerator:MarkRegisterNotUsed(State, Register)
  for Idx = #IrGenerator.Scopes, 1, -1 do
    local Scope = IrGenerator.Scopes[Idx]

    for _, VariableRegister in pairs(Scope) do
      if VariableRegister == Register then
        return
      end
    end
  end

  IrGenerator.Registers[Register] = false
end

function IrGenerator:DefineVariable(State, Variable, Value, Global)
  local Scope = IrGenerator.Scopes[#IrGenerator.Scopes]
  local VariableRegister = IrGenerator:AllocateRegister(State, Global)
  local VariableNameConstant = IrGenerator:AddConstant(Variable.Name)
  Scope[Variable.Name] = VariableRegister

  IrGenerator.Ir = {
    [1] = "Declaration.Variable",
    [2] = VariableRegister,
    [3] = VariableNameConstant,
  }
  IrGenerator:NewIr(State)

  if Value then
    local ValueRegister = IrGenerator:Generate(State, Value)

    IrGenerator.Ir = {
      [1] = "Move",
      [2] = ValueRegister,
      [3] = VariableRegister,
    }
    IrGenerator:NewIr(State)
    IrGenerator:MarkRegisterNotUsed(State, ValueRegister)
  end

  return VariableRegister
end

function IrGenerator:NewSymbol(State, NamespaceId)
  local SymbolId = IrGenerator.Symbols[NamespaceId]

  IrGenerator.Symbols[NamespaceId] = IrGenerator.Symbols[NamespaceId] + 1
  return SymbolId
end

function IrGenerator:PushScope(State)
  table.insert(IrGenerator.Scopes, {})
end

function IrGenerator:PopScope(State)
  local Scope = table.remove(IrGenerator.Scopes)

  for _, Register in pairs(Scope) do
    IrGenerator.Registers[Register] = false
  end
end

function IrGenerator:GenerateBody(State, Body, Label)
  local PreviousLabel = IrGenerator.Label
  IrGenerator:PushScope(State)
  IrGenerator.Label = Label

  for _, Ast in ipairs(Body) do
    IrGenerator:Generate(State, Ast)
  end

  IrGenerator:PopScope(State)
  IrGenerator.Label = PreviousLabel
end

function IrGenerator:GenerateFunction(State, Ast)
  local FunctionLabel = IrGenerator:NewSymbol(State, IrGenerator.FunctionNamespace)
  local FunctionNameConstant = IrGenerator:AddConstant(Ast.Name.Name)

  IrGenerator.Ir = {
    [1] = "Declaration.Function",
    [2] = FunctionLabel,
    [3] = FunctionNameConstant,
  }
  IrGenerator:NewIr(State)

  local PreviousLabel = IrGenerator.Label
  IrGenerator.Label = FunctionLabel

  local Scope = IrGenerator.Scopes[#IrGenerator.Scopes]
  for _, Argument in pairs(Ast.Arguments) do
    local ArgumentRegister = IrGenerator:DefineVariable(State, Argument)

    IrGenerator.Ir = {
      [1] = "Pop",
      [2] = 1,
      [3] = ArgumentRegister,
    }
    IrGenerator:NewIr(State)
  end

  IrGenerator:GenerateBody(State, Ast.Body, FunctionLabel)

  IrGenerator.Label = PreviousLabel
end

function IrGenerator:GenerateFunctionCall(State, Ast)
  local FunctionName = IrGenerator:Generate(State, Ast.Name)

  for _, Argument in ipairs(Ast.Arguments) do
    local ArgumentRegister = IrGenerator:Generate(State, Argument)
    IrGenerator.Ir = {
      [1] = "Push",
      [2] = IrGenerator.DataStack,
      [3] = ArgumentRegister,
    }
    IrGenerator:NewIr(State)
    IrGenerator:MarkRegisterNotUsed(State, ArgumentRegister)
  end

  local PcRegister = IrGenerator:AllocateRegister(State)

  IrGenerator.Ir = {
    [1] = "Get.Pc",
    [2] = PcRegister,
    [3] = 1,
  }
  IrGenerator:NewIr(State)

  IrGenerator.Ir = {
    [1] = "Push",
    [2] = 2,
    [3] = PcRegister,
  }
  IrGenerator:NewIr(State)

  IrGenerator.Ir = {
    [1] = "Call",
    [2] = FunctionName,
  }
  IrGenerator:NewIr(State)
  IrGenerator:MarkRegisterNotUsed(State, FunctionName)
end

function IrGenerator:GenerateIdentifier(State, Ast)
  for Idx = #IrGenerator.Scopes, 1, -1 do
    local Scope = IrGenerator.Scopes[Idx]

    for Variable, Register in pairs(Scope) do
      if Variable == Ast.Name then
        return Register
      end
    end
  end

  local Constant = IrGenerator:AddConstant(Ast.Name)
  local ResultRegister = IrGenerator:AllocateRegister(State)
  IrGenerator.Ir = {
    [1] = "Load.Constant",
    [2] = Constant,
    [3] = ResultRegister,
  }
  IrGenerator:NewIr(State)

  return ResultRegister
end

function IrGenerator:GenerateString(State, Ast)
  local Constant = IrGenerator:AddConstant(Ast.Value)
  local ResultRegister = IrGenerator:AllocateRegister(State)
  IrGenerator.Ir = {
    [1] = "Load.Constant",
    [2] = Constant,
    [3] = ResultRegister,
  }
  IrGenerator:NewIr(State)

  return ResultRegister
end

function IrGenerator:GenerateBinary(State, Ast)
  local ResultRegister = IrGenerator:AllocateRegister(State)
  local LeftRegister = IrGenerator:Generate(State, Ast.Left)
  local RightRegister = IrGenerator:Generate(State, Ast.Right)

  local Operators = {
    ["+"] = "Add",
    ["-"] = "Subtract",
    ["*"] = "Multiply",
    ["/"] = "Divide",
    ["//"] = "FloorDivide",
    ["%"] = "Modulo",
    ["^"] = "Power",
    ["&"] = "BitwiseAnd",
    ["|"] = "BitwiseOr",
    ["~"] = "BitwiseXor",
    ["<<"] = "ShiftLeft",
    [">>"] = "ShiftRight",
    [".."] = "Concatenate",
    ["=="] = "Equal",
    ["~="] = "NotEqual",
    ["<"] = "LessThan",
    ["<="] = "LessThanOrEqual",
    [">"] = "GreaterThan",
    [">="] = "GreaterThanOrEqual",
  }
  local Opcode = Operators[Ast.Operator] or "Unknown"

  IrGenerator.Ir = {
    [1] = Opcode,
    [2] = LeftRegister,
    [3] = RightRegister,
    [4] = ResultRegister,
  }
  IrGenerator:NewIr(State)
  IrGenerator:MarkRegisterNotUsed(State, LeftRegister)
  IrGenerator:MarkRegisterNotUsed(State, RightRegister)

  return ResultRegister
end

function IrGenerator:GenerateUnary(State, Ast)
  local ResultRegister = IrGenerator:AllocateRegister(State)
  local OperandRegister = IrGenerator:Generate(State, Ast.Operand)

  local Operators = {
    ["not"] = "Not",
    ["-"] = "Negate",
    ["~"] = "BitwiseNot",
    ["#"] = "Length",
  }
  local Opcode = Operators[Ast.Operator] or "Unknown"

  IrGenerator.Ir = {
    [1] = Opcode,
    [2] = OperandRegister,
    [3] = ResultRegister,
  }
  IrGenerator:NewIr(State)
  IrGenerator:MarkRegisterNotUsed(State, OperandRegister)

  return ResultRegister
end

function IrGenerator:GenerateNumber(State, Ast)
  local ResultRegister = IrGenerator:AllocateRegister(State)
  IrGenerator.Ir = {
    [1] = "Load.Number",
    [2] = Ast.Value,
    [3] = ResultRegister,
  }
  IrGenerator:NewIr(State)

  return ResultRegister
end

function IrGenerator:GenerateBoolean(State, Ast)
  local ResultRegister = IrGenerator:AllocateRegister(State)
  IrGenerator.Ir = {
    [1] = "Load.Boolean",
    [2] = Ast.Value,
    [3] = ResultRegister,
  }
  IrGenerator:NewIr(State)

  return ResultRegister
end

function IrGenerator:GenerateVariableDeclaration(State, Ast)
  local Scope = IrGenerator.Scopes[#IrGenerator.Scopes]
  local Global = false

  if IrGenerator.StartLabel == IrGenerator.Label then
    Global = true
  end

  for Idx, Variable in pairs(Ast.Name) do
    local Value = Ast.Value[((Idx - 1) % #Ast.Value) + 1]
    IrGenerator:DefineVariable(State, Variable, Value, Global)
  end
end

function IrGenerator:GenerateVariableAssign(State, Ast)
  for Idx, Variable in pairs(Ast.Name) do
    local Value = Ast.Value[((Idx - 1) % #Ast.Value) + 1]

    local VariableRegister = IrGenerator:Generate(State, Variable)
    local ValueRegister = IrGenerator:Generate(State, Value)

    IrGenerator.Ir = {
      [1] = "Move",
      [2] = ValueRegister,
      [3] = VariableRegister,
    }
    IrGenerator:NewIr(State)
    IrGenerator:MarkRegisterNotUsed(State, ValueRegister)
    IrGenerator:MarkRegisterNotUsed(State, VariableRegister)
  end
end

function IrGenerator:GenerateGroup(State, Ast)
  return IrGenerator:Generate(State, Ast.Expression)
end

function IrGenerator:GenerateIf(State, Ast)
  local BodyLabel = IrGenerator:NewSymbol(State, IrGenerator.FunctionNamespace)
  local ElseLabel

  local ConditionRegister = IrGenerator:Generate(State, Ast.Condition)

  if Ast.Else then
    ElseLabel = IrGenerator:NewSymbol(State, IrGenerator.FunctionNamespace)

    IrGenerator.Ir = {
      [1] = "Jump.False",
      [2] = ConditionRegister,
      [3] = ElseLabel,
    }
    IrGenerator:NewIr(State)
  end

  IrGenerator.Ir = {
    [1] = "Jump.True",
    [2] = ConditionRegister,
    [3] = BodyLabel,
  }
  IrGenerator:NewIr(State)

  IrGenerator:MarkRegisterNotUsed(State, ConditionRegister)

  local AfterLabel = IrGenerator:NewSymbol(State, IrGenerator.FunctionNamespace)
  local PreviousLabel = IrGenerator.Label

  IrGenerator:GenerateBody(State, Ast.Body, BodyLabel)
  IrGenerator.Label = BodyLabel
  IrGenerator.Ir = {
    [1] = "Jump.Always",
    [2] = AfterLabel,
  }
  IrGenerator:NewIr(State)

  IrGenerator.Label = PreviousLabel

  if Ast.Else then
    IrGenerator:GenerateBody(State, Ast.Else, ElseLabel)
    IrGenerator.Label = ElseLabel
    IrGenerator.Ir = {
      [1] = "Jump.Always",
      [2] = AfterLabel,
    }
    IrGenerator:NewIr(State)
  end

  IrGenerator.Label = AfterLabel
end

function IrGenerator:GenerateWhile(State, Ast)
  local ConditionLabel = IrGenerator:NewSymbol(State, IrGenerator.FunctionNamespace)
  local BodyLabel = IrGenerator:NewSymbol(State, IrGenerator.FunctionNamespace)
  local AfterLabel = IrGenerator:NewSymbol(State, IrGenerator.FunctionNamespace)

  local BodyStartIdx = #IrGenerator.BodyStarts + 1
  table.insert(IrGenerator.BodyStarts, BodyLabel)

  local BodyEndIdx = #IrGenerator.BodyEnds + 1
  table.insert(IrGenerator.BodyEnds, AfterLabel)

  IrGenerator.Ir = {
    [1] = "Jump.Always",
    [2] = ConditionLabel,
  }
  IrGenerator:NewIr(State)

  IrGenerator.Label = ConditionLabel

  local ConditionRegister = IrGenerator:Generate(State, Ast.Condition)

  IrGenerator.Ir = {
    [1] = "Jump.True",
    [2] = ConditionRegister,
    [3] = BodyLabel,
  }
  IrGenerator:NewIr(State)

  IrGenerator.Ir = {
    [1] = "Jump.Always",
    [2] = AfterLabel,
  }
  IrGenerator:NewIr(State)

  IrGenerator:GenerateBody(State, Ast.Body, BodyLabel)
  IrGenerator.Label = BodyLabel
  IrGenerator.Ir = {
    [1] = "Jump.Always",
    [2] = ConditionLabel,
  }
  IrGenerator:NewIr(State)

  table.remove(IrGenerator.BodyStarts, BodyStartIdx)
  table.remove(IrGenerator.BodyEnds, BodyEndIdx)

  IrGenerator.Label = AfterLabel
end

function IrGenerator:GenerateNil(State, Ast)
  local ResultRegister = IrGenerator:AllocateRegister(State)

  IrGenerator.Ir = {
    [1] = "Load.Nil",
    [2] = ResultRegister,
  }
  IrGenerator:NewIr(State)

  return ResultRegister
end

function IrGenerator:GenerateReturn(State, Ast)
  for Idx = #Ast.Value, 1, -1 do
    local Value = Ast.Value[Idx]
    local ValueRegister = IrGenerator:Generate(State, Value)

    IrGenerator.Ir = {
      [1] = "Push",
      [2] = IrGenerator.DataStack,
      [3] = ValueRegister,
    }
    IrGenerator:NewIr(State)
  end

  local ReturnCountRegister = IrGenerator:Generate(State, {
    Kind = "Number",
    Value = #Ast.Value,
  })

  IrGenerator.Ir = {
    [1] = "Push",
    [2] = IrGenerator.DataStack,
    [3] = ReturnCountRegister,
  }
  IrGenerator:NewIr(State)

  local PcRegister = IrGenerator:AllocateRegister(State)
  IrGenerator.Ir = {
    [1] = "Pop",
    [2] = IrGenerator.CallStack,
    [3] = PcRegister,
  }
  IrGenerator:NewIr(State)

  IrGenerator.Ir = {
    [1] = "Jump.Always.Register",
    [2] = PcRegister,
  }
  IrGenerator:NewIr(State)

  IrGenerator:MarkRegisterNotUsed(State, PcRegister)
end

function IrGenerator:GenerateBreak(State, Ast)
  local BodyEnd = IrGenerator.BodyEnds[#IrGenerator.BodyEnds]

  IrGenerator.Ir = {
    [1] = "Jump.Always",
    [2] = BodyEnd,
  }
  IrGenerator:NewIr(State)
end

function IrGenerator:Generate(State, Ast)
  if Ast.Row then
    IrGenerator.Ir = {
      [1] = "Row",
      [2] = Ast.Row,
    }
    IrGenerator:NewIr(State)
  end

  if Ast.Kind == "String" then
    return IrGenerator:GenerateString(State, Ast)
  elseif Ast.Kind == "Number" then
    return IrGenerator:GenerateNumber(State, Ast)
  elseif Ast.Kind == "Boolean" then
    return IrGenerator:GenerateBoolean(State, Ast)
  elseif Ast.Kind == "Nil" then
    return IrGenerator:GenerateNil(State, Ast)
  elseif Ast.Kind == "Binary" then
    return IrGenerator:GenerateBinary(State, Ast)
  elseif Ast.Kind == "Unary" then
    return IrGenerator:GenerateUnary(State, Ast)
  elseif Ast.Kind == "Group" then
    return IrGenerator:GenerateGroup(State, Ast)
  elseif Ast.Kind == "Identifier" then
    return IrGenerator:GenerateIdentifier(State, Ast)
  elseif Ast.Kind == "FunctionDeclaration" then
    return IrGenerator:GenerateFunction(State, Ast)
  elseif Ast.Kind == "FunctionCall" then
    return IrGenerator:GenerateFunctionCall(State, Ast)
  elseif Ast.Kind == "VariableDeclaration" then
    return IrGenerator:GenerateVariableDeclaration(State, Ast)
  elseif Ast.Kind == "VariableAssign" then
    return IrGenerator:GenerateVariableAssign(State, Ast)
  elseif Ast.Kind == "If" then
    return IrGenerator:GenerateIf(State, Ast)
  elseif Ast.Kind == "While" then
    return IrGenerator:GenerateWhile(State, Ast)
  elseif Ast.Kind == "Return" then
    return IrGenerator:GenerateReturn(State, Ast)
  elseif Ast.Kind == "Break" then
    return IrGenerator:GenerateBreak(State, Ast)
  else
    Logger:Error(
      State,
      "InternalError",
      "Couldn't find a handler for %s when generating Ir for it",
      Ast.Kind or (type(Ast) .. " (type)")
    )
  end
end

function IrGenerator:ResolveLabels(State)
  local Labels = {}

  for Pc, Ir in ipairs(IrGenerator.Program) do
    if Labels[Ir[0]] == nil then
      Labels[Ir[0]] = Pc
    end
  end

  for _, Ir in ipairs(IrGenerator.Program) do
    local IsaIr = Isa[Ir[1]]

    for Idx = 2, #Ir do
      local IsaArgument = IsaIr.Arguments[Idx - 1]

      if IsaArgument.Type == "Label" then
        local Label = Labels[Ir[Idx]]

        if Label == nil then
          Logger:FatalAssert(State, "InternalError", "Unresolved label: %s", Ir[Idx])
        end

        Ir[Idx] = Label
      end
    end
  end
end

function IrGenerator:GenerateIr(State, GenerateLuaIr)
  local FileConstant = IrGenerator:AddConstant(State.File.Name)
  IrGenerator.Ir = {
    [1] = "File",
    [2] = FileConstant,
  }
  IrGenerator:NewIr(State)

  local FunctionNameConstant = IrGenerator:AddConstant("__generated_initialize_variables")

  IrGenerator.Label = IrGenerator:NewSymbol(State, IrGenerator.FunctionNamespace)
  IrGenerator.StartLabel = IrGenerator.Label
  IrGenerator.Ir = {
    [1] = "Declaration.Function",
    [2] = IrGenerator.Label,
    [3] = FunctionNameConstant,
  }
  IrGenerator:NewIr(State)

  table.insert(IrGenerator.Scopes, {})

  for _, Ast in ipairs(State.Ast) do
    local ResultRegister = IrGenerator:Generate(State, Ast)

    if ResultRegister then
      IrGenerator:MarkRegisterNotUsed(State, ResultRegister)
    end
  end

  State.Program = {
    Ir = IrGenerator.Program,
    Constants = IrGenerator.Constants,
  }

  if GenerateLuaIr then
    GenerateLuaIr(Rua, State)
  end

  IrGenerator:ResolveLabels(State)
end

function LuaIrGenerator:GenerateArguments(Symbols, Ir)
  local Arguments = {}

  local Opcode = Ir[1]
  local IsaCommand = Isa[Opcode]
  local IsaArguments = IsaCommand.Arguments

  local AllowedToQuote = true

  for Idx = 2, #Ir do
    local IsaArgument = IsaArguments[Idx - 1]
    local Argument = Ir[Idx]
    local Prefix = ""

    if IsaArgument.Type == "Register" then
      Prefix = "%"
      if Argument > IrGenerator.GlobalRegisterOffset then
        Prefix = "&"
      end

      local Name = Symbols[IrGenerator.VariableNamespace][Argument]
      if Name then
        AllowedToQuote = false
        if type(Name) == "table" then
          Argument = Name.Name
        else
          Argument = Name
        end
      else
        if Prefix == "&" then
          Argument = Argument - IrGenerator.GlobalRegisterOffset
        end
      end
    elseif IsaArgument.Type == "Constant" then
      Prefix = "$"
    elseif IsaArgument.Type == "Label" then
      Prefix = "@"
    end

    if type(Argument) == "string" and AllowedToQuote then
      Arguments[#Arguments + 1] = Prefix .. string.format("%q", Argument)
    else
      Arguments[#Arguments + 1] = Prefix .. tostring(Argument)
    end
  end

  return table.concat(Arguments, ", ")
end

function LuaIrGenerator:GenerateFunction(Symbols, Label)
  local FunctionName = Symbols[IrGenerator.FunctionNamespace][Label]
  if FunctionName == nil then
    FunctionName = "__anonymous_block_" .. Label
  end

  return string.format("function %s()", FunctionName)
end

function LuaIrGenerator:GenerateCommand(Symbols, Ir, Indent)
  local IndentString = ("  "):rep(Indent)
  local Arguments = LuaIrGenerator:GenerateArguments(Symbols, Ir)

  return string.format("%s%s %s", IndentString, Ir[1]:lower(), Arguments)
end

function LuaIrGenerator:Generate(State)
  local Output = {}
  local Symbols = {}
  local LastLabel = 0

  Symbols[IrGenerator.FunctionNamespace] = {}
  Symbols[IrGenerator.VariableNamespace] = {}

  for Idx, Constant in pairs(State.Program.Constants) do
    Output[#Output + 1] = string.format("constant %d, %q", Idx, Constant)
  end

  Output[#Output + 1] = ""

  for _, Ir in ipairs(State.Program.Ir) do
    if Ir[1] == "Declaration.Function" then
      local FunctionName = IrGenerator.Constants[Ir[3]]
      Symbols[IrGenerator.FunctionNamespace][Ir[2]] = FunctionName
    elseif Ir[1] == "Declaration.Variable" then
      Symbols[IrGenerator.VariableNamespace][Ir[2]] = Ir[3]
    end
  end

  for _, Ir in ipairs(State.Program.Ir) do
    local Kind = Ir[1]

    if Kind ~= "File" and Kind ~= "Row" and (not Kind:find("Declaration")) then
      local Label = Ir[0]
      if Label ~= LastLabel then
        if LastLabel ~= 0 then
          Output[#Output + 1] = "end\n"
        end

        if Label ~= 0 then
          Output[#Output + 1] = LuaIrGenerator:GenerateFunction(Symbols, Label)
        end

        LastLabel = Label
      end

      local Indent = 0
      if Label ~= 0 then
        Indent = 1
      end

      Output[#Output + 1] = LuaIrGenerator:GenerateCommand(Symbols, Ir, Indent)
    end
  end

  if LastLabel ~= 0 then
    Output[#Output + 1] = "end"
  end

  State.LuaIr = table.concat(Output, "\n")
end

function BytecodeGenerator:Reset(State)
  State.Program.Bytecode = ""
end

function BytecodeGenerator:WriteBytes(State, Bytes)
  State.Program.Bytecode = State.Program.Bytecode .. Bytes
end

function BytecodeGenerator:WriteUint8(State, Value)
  if Value < 0 or Value > 0xFF or Value % 1 ~= 0 then
    Logger:Error(State, "InternalError", "Invalid uint8 value: %s", Value)
  end

  BytecodeGenerator:WriteBytes(State, string.char(Value))
end

function BytecodeGenerator:WriteInt8(State, Value)
  if Value < -0x80 or Value > 0x7F or Value % 1 ~= 0 then
    Logger:Error(State, "InternalError", "Invalid int8 value: %s", Value)
  end

  if Value < 0 then
    Value = Value + 0x100
  end

  BytecodeGenerator:WriteUint8(State, Value)
end

function BytecodeGenerator:WriteUint16(State, Value)
  if Value < 0 or Value > 0xFFFF or Value % 1 ~= 0 then
    Logger:Error(State, "InternalError", "Invalid uint16 value: %s", Value)
  end

  for I = 0, 1 do
    BytecodeGenerator:WriteUint8(State, math.floor(Value / (256 ^ I)) % 256)
  end
end

function BytecodeGenerator:WriteInt16(State, Value)
  if Value < -0x8000 or Value > 0x7FFF or Value % 1 ~= 0 then
    Logger:Error(State, "InternalError", "Invalid int16 value: %s", Value)
  end

  if Value < 0 then
    Value = Value + 0x10000
  end

  BytecodeGenerator:WriteUint16(State, Value)
end

function BytecodeGenerator:WriteUint32(State, Value)
  if Value < 0 or Value > 0xFFFFFFFF or Value % 1 ~= 0 then
    Logger:Error(State, "InternalError", "Invalid uint32 value: %s", Value)
  end

  for I = 0, 3 do
    BytecodeGenerator:WriteUint8(State, math.floor(Value / (256 ^ I)) % 256)
  end
end

function BytecodeGenerator:WriteInt32(State, Value)
  if Value < -0x80000000 or Value > 0x7FFFFFFF or Value % 1 ~= 0 then
    Logger:Error(State, "InternalError", "Invalid int32 value: %s", Value)
  end

  if Value < 0 then
    Value = Value + 0x100000000
  end

  BytecodeGenerator:WriteUint32(State, Value)
end

function BytecodeGenerator:WriteFloat32(State, Value)
  local Number = FFI.new("float[1]", Value)
  local Bytes = FFI.cast("uint8_t*", Number)

  for Idx = 0, 3 do
    BytecodeGenerator:WriteUint8(State, Bytes[Idx])
  end
end

function BytecodeGenerator:WriteFloat64(State, Value)
  local Number = FFI.new("double[1]", Value)
  local Bytes = FFI.cast("uint8_t*", Number)

  for Idx = 0, 7 do
    BytecodeGenerator:WriteUint8(State, Bytes[Idx])
  end
end

function BytecodeGenerator:WriteString(State, Value)
  BytecodeGenerator:WriteUint32(State, #Value)
  BytecodeGenerator:WriteBytes(State, Value)
end

function BytecodeGenerator:Generate(State, Command)
  local IsaCommand = Isa[Command[1]]
  local Opcode = IsaCommand.Opcode

  BytecodeGenerator:WriteUint8(State, Opcode)

  for Idx = 2, #Command do
    local IsaArgument = IsaCommand.Arguments[Idx - 1]
    local Argument = Command[Idx]

    if IsaArgument.Type == "Constant" then
      Argument = Argument - 1
      BytecodeGenerator:WriteUint32(State, Argument)
    elseif IsaArgument.Type == "Label" then
      BytecodeGenerator:WriteUint32(State, Argument)
    elseif IsaArgument.Type == "Register" then
      Argument = Argument - 1
      BytecodeGenerator:WriteUint16(State, Argument)
    elseif IsaArgument.Type == "Boolean" then
      BytecodeGenerator:WriteUint8(State, Argument)
    elseif IsaArgument.Type == "Number" then
      BytecodeGenerator:WriteFloat32(State, Argument)
    end
  end
end

function BytecodeGenerator:GenerateBytecode(State)
  BytecodeGenerator:WriteUint32(State, #State.Program.Constants)
  for _, Constant in ipairs(State.Program.Constants) do
    BytecodeGenerator:WriteString(State, Constant)
  end

  for _, Ir in ipairs(State.Program.Ir) do
    BytecodeGenerator:Generate(State, Ir)
  end
end

function BytecodeGenerator:BuildFile(State)
  BytecodeGenerator:WriteBytes(State, "\127Rua")
  BytecodeGenerator:GenerateBytecode(State)
end

return { IrGenerator = IrGenerator, LuaIrGenerator = LuaIrGenerator, BytecodeGenerator = BytecodeGenerator }
