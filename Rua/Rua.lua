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

local Rua = {}
Rua.Version = "0.2.0" -- TODO: Need to bump version

_G.Rua = Rua

local Ansi = {
  Reset = "\27[0m",
  Yellow = "\27[33m",
  Red = "\27[31m",
  RuaRed = "\27[38;2;255;100;100m",
  LuaBlue = "\27[38;2;100;200;255m",
}

local Logger = {}
_G.Logger = Logger

local LuaFrontEnd = require("Rua.LuaFrontEnd")
local CFrontEnd = require("Rua.CFrontEnd")

function StringEscape(String)
  return (
    String:gsub(".", function(Character)
      local Byte = string.byte(Character)

      if Byte < 32 or Byte >= 127 or Character == "\\" or Character == '"' or Character == "%" then
        return string.format("\\%03d", Byte)
      end

      return Character
    end)
  )
end

function Logger:PrintTable(Value, Indent)
  Indent = Indent or 0

  for Key, Item in pairs(Value) do
    io.write(string.rep("  ", Indent))
    if type(Key) == "string" then
      io.write(string.format("[%q] = ", Key))
    else
      io.write(string.format("[%s] = ", Key))
    end

    if type(Item) == "table" then
      io.write("{\n")
      Logger:PrintTable(Item, Indent + 1)
      io.write(string.rep("  ", Indent) .. "}\n")
    else
      if type(Item) == "string" then
        io.write(string.format("%q\n", Item))
      else
        io.write(string.format("%s\n", Item))
      end
    end
  end
end

function Logger:Error(State, ErrorType, ErrorMessageFormat, ...)
  local Format = "%sRua:%s %s:%d:%d: %sError:%s %s: %s\n"

  State.ErrorMessage = string.format(ErrorMessageFormat, ...)

  io.write(
    string.format(
      Format,
      Ansi.RuaRed,
      Ansi.Reset,
      State.File.Name,
      State.File.Row,
      State.File.Column,
      Ansi.Red,
      Ansi.Reset,
      ErrorType,
      State.ErrorMessage
    )
  )

  State.Stop = true

  if Rua._DevMode then
    io.write(
      string.format(
        "%sLua:%s traceback:\n%s\n",
        Ansi.LuaBlue,
        Ansi.Reset,
        debug.traceback():gsub("stack traceback:\n", ""):gsub("	", "   ")
      )
    )
  end

  os.exit(1)

  return State.ErrorMessage
end

function Rua:Tokenize(State)
  local Tokenizer = State.Backend.Tokenizer

  Tokenizer:Reset(State)
  Tokenizer:Tokenize(State)
end

function Rua:Parse(State)
  local Parser = State.Backend.Parser

  Parser:Reset(State)
  Parser:Parse(State)
end

function Rua:Desugar(State)
  local AstDesugar = State.Backend.AstDesugar

  AstDesugar:DesugarAst(State, State.Ast)
end

function Rua:GenerateIr(State)
  local IrGenerator = State.Backend.IrGenerator
  local GenerateTextIr

  if Rua._DevMode then
    GenerateTextIr = Rua.GenerateTextIr
  end

  IrGenerator:Reset(State)
  IrGenerator:GenerateIr(State, GenerateTextIr)
end

function Rua:GenerateTextIr(State)
  local TextIrGenerator = State.Backend.TextIrGenerator

  TextIrGenerator:Generate(State)
end

function Rua:GenerateBytecode(State)
  local BytecodeGenerator = State.Backend.BytecodeGenerator

  BytecodeGenerator:Reset(State)
  BytecodeGenerator:GenerateBytecode(State)
end

function Rua:BuildFile(State)
  local BytecodeGenerator = State.Backend.BytecodeGenerator

  BytecodeGenerator:Reset(State)
  BytecodeGenerator:BuildFile(State)
end

function Rua.new()
  local State = {
    File = {},
    Tokens = {},
    Ast = {},
    Ir = {},
    Program = {},
  }

  return State
end

function Rua:Compile(State)
  local FileName = State.FileName
  local Language = State.Language

  local FilePtr, Error = io.open(FileName, "r")
  if not FilePtr then
    return nil, Error
  end
  State.File.Content = FilePtr:read("*a")
  State.File.Name = FileName
  FilePtr:close()

  if Language == "lua" then
    State.Backend = LuaFrontEnd
  elseif Language == "c" then
    State.Backend = CFrontEnd
  end

  Rua:Tokenize(State)
  if Rua._DevMode then
    Logger:PrintTable(State.Tokens)
  end

  Rua:Parse(State)
  if Rua._DevMode then
    Logger:PrintTable(State.Ast)
  end

  Rua:Desugar(State)
  if Rua._DevMode and State.Language ~= "c" then
    Logger:PrintTable(State.Ast)
  end

  Rua:GenerateIr(State)

  if Rua._DevMode then
    Logger:PrintTable(State.Program.Ir)

    local IrFile = io.open("Dev/Ir.c", "w")

    IrFile:write(State.TextIr)
    IrFile:close()
  end

  --[[
  Rua:BuildFile(State)

  if Rua._DevMode then
    local FilePtr = io.open("Dev/Bytecode", "wb")

    FilePtr:write(State.Program.Bytecode)
    FilePtr:close()
  end
  ]]

  return State.Program.Bytecode, nil
end

return Rua
