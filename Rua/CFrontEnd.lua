local IrGenerators = require("Rua.CIrGenerator")
local IrGenerator = IrGenerators.IrGenerator
local TxtIrGenerator = IrGenerators.LuaIrGenerator
local BytecodeGenerator = IrGenerators.BytecodeGenerator

local Tokenizer = {}
local Parser = {}
local AstDesugar = {}
local Logger = _G.Logger

local BaseIdent = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_"
local BasePunct = "(){}[];,:."
local BaseDigits = "0123456789"
local BaseOperators = "=<>!&|+-*/^%"
local Whitespace = "\n\t\r "

local Keywords = {}

local function TableHasString(Table, Value)
  for _, Item in pairs(Table) do
    if type(Item) == "string" and Item == Value then
      return true
    end
  end

  return false
end

local function StringHasLetter(String, Letter)
  return Letter ~= "" and string.find(String, Letter, 1, true) ~= nil
end

local function GenerateRandomName()
  local Characters = BaseIdent .. BaseDigits
  local Result = {}

  for Idx = 1, 16 do
    local RandomIndex = math.random(#Characters)
    Result[Idx] = Characters:sub(RandomIndex, RandomIndex)
  end

  return "__Rua_" .. table.concat(Result)
end

function Tokenizer:Reset(State)
  Tokenizer.Index = 1
  Tokenizer.Row = 1
  Tokenizer.Column = 1
  Tokenizer.Character = {}
end

function Tokenizer:Advance(State, Step)
  Step = Step or 1

  local Direction = Step > 0 and 1 or -1

  Tokenizer.Character = State.File.Content:sub(Tokenizer.Index, Tokenizer.Index)

  for Idx = 1, math.abs(Step) do
    Tokenizer.Character = State.File.Content:sub(Tokenizer.Index, Tokenizer.Index)
    Tokenizer.Index = Tokenizer.Index + Direction

    if Tokenizer.Character == "\n" then
      Tokenizer.Row = Tokenizer.Row + 1
      Tokenizer.Column = 1
    else
      Tokenizer.Column = Tokenizer.Column + 1
    end
  end
end

function Tokenizer:NewToken(State, Kind, Value)
  local Token = {}

  Token.Row = Tokenizer.Row
  Token.Column = Tokenizer.Column
  Token.Kind = Kind
  Token.Value = Value

  table.insert(State.Tokens, Token)
end

function Tokenizer:Tokenize(State)
  Tokenizer:Advance(State, 0)

  while #Tokenizer.Character > 0 do
    if StringHasLetter(Whitespace, Tokenizer.Character) then
      goto continue
    elseif StringHasLetter(BaseIdent, Tokenizer.Character) then
      local Start = Tokenizer.Index - 1

      while StringHasLetter(BaseIdent, Tokenizer.Character) do
        Tokenizer:Advance(State, 1)
      end

      Tokenizer:Advance(State, -1)
      local End = Tokenizer.Index - 1

      local Ident = State.File.Content:sub(Start, End)
      Tokenizer:NewToken(State, "Ident", Ident)
    else
    end

    ::continue::
    Tokenizer:Advance(State, 1)
  end
end

return {
  Tokenizer = Tokenizer,
  Parser = Parser,
  AstDesugar = AstDesugar,
  IrGenerator = IrGenerator,
  LuaIrGenerator = TxtIrGenerator,
  BytecodeGenerator = BytecodeGenerator,
}
