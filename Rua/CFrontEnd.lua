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
local BaseQuotes = "\"'"
local Whitespace = "\n\t\r "
local Keywords = {
  "auto",
  "break",
  "case",
  "char",
  "const",
  "continue",
  "default",
  "do",
  "double",
  "else",
  "enum",
  "extern",
  "float",
  "for",
  "goto",
  "if",
  "inline",
  "int",
  "long",
  "register",
  "restrict",
  "return",
  "short",
  "signed",
  "sizeof",
  "static",
  "struct",
  "switch",
  "typedef",
  "union",
  "unsigned",
  "void",
  "volatile",
  "while",
  "_Bool",
  "_Complex",
  "_Imaginary",
}

local Types = {
  "auto",
  "char",
  "double",
  "float",
  "enum",
  "int",
  "long",
  "short",
  "signed",
  "struct",
  "union",
  "unsigned",
  "void",
  "_Bool",
  "_Complex",
  "_Imaginary",
}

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

  State.File.Row = Tokenizer.Row
  State.File.Column = Tokenizer.Column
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
      Tokenizer:Advance(State, 1)
      goto continue
    elseif StringHasLetter(BaseIdent, Tokenizer.Character) then
      local Start = Tokenizer.Index - 1

      while StringHasLetter(BaseIdent, Tokenizer.Character) do
        Tokenizer:Advance(State, 1)
      end

      Tokenizer:Advance(State, -1)
      local End = Tokenizer.Index - 1

      local Ident = State.File.Content:sub(Start, End)
      local IsKeyword = TableHasString(Keywords, Ident)

      Tokenizer:NewToken(State, IsKeyword and "Keyword" or "Ident", Ident)
      Tokenizer:Advance(State, 1)
    elseif StringHasLetter(BasePunct, Tokenizer.Character) then
      local Punct = Tokenizer.Character

      Tokenizer:NewToken(State, "Punct", Punct)
      Tokenizer:Advance(State, 1)
    elseif StringHasLetter(BaseOperators, Tokenizer.Character) then
      local Operator = Tokenizer.Character

      Tokenizer:Advance(State, 1)
      if StringHasLetter(BaseOperators, Tokenizer.Character) then
        Operator = Operator .. Tokenizer.Character
      else
        Tokenizer:Advance(State, -1)
      end

      Tokenizer:NewToken(State, "Operator", Operator)
      Tokenizer:Advance(State, 1)
    elseif StringHasLetter(BaseQuotes, Tokenizer.Character) then
      local Quote = Tokenizer.Character
      Tokenizer:Advance(State, 1)
      local Start = Tokenizer.Index - 1

      while Tokenizer.Character ~= Quote do
        Tokenizer:Advance(State, 1)

        -- TODO: Handle escape

        if #Tokenizer.Character <= 0 then
          Logger:Error(State, "SyntaxError", "Unterminated string")
          break
        end
      end

      Tokenizer:Advance(State, -1)
      local End = Tokenizer.Index - 1
      local String = State.File.Content:sub(Start, End)

      Tokenizer:NewToken(State, "String", String)
      Tokenizer:Advance(State, 2)
    elseif StringHasLetter(BaseDigits, Tokenizer.Character) then
      local Start = Tokenizer.Index - 1
      local HasDot = false
      local FirstDigit = Tokenizer.Character
      local Base = 10

      while StringHasLetter(BaseDigits, Tokenizer.Character) do
        Tokenizer:Advance(State, 1)

        if FirstDigit == "0" then
          if Tokenizer.Character:lower() == "x" then
            Base = 16
            Start = Tokenizer.Index + 1
          elseif Tokenizer.Character:lower() == "o" then
            Base = 8
            Start = Tokenizer.Index + 1
          end
        elseif FirstDigit == "o" then
          Base = 8
          Start = Tokenizer.Index + 1
        elseif Tokenizer.Character == "." then
          if not HasDot then
            HasDot = true
            Tokenizer:Advance(State, 1)
          else
            local End = Tokenizer.Index
            local NumberString = State.File.Content:sub(Start, End)

            Logger:Error(State, "SyntaxError", "Invalid number literal: %s", NumberString)
          end
        end

        FirstDigit = false
      end

      Tokenizer:Advance(State, -1)
      local End = Tokenizer.Index - 1
      local NumberString = State.File.Content:sub(Start, End)
      local Number = tonumber(NumberString)

      if not Number then
        Logger:Error(State, "SyntaxError", "Invalid number literal: %s", NumberString)
      end

      Tokenizer:NewToken(State, "Number", Number)
      Tokenizer:Advance(State, 1)
    else
      Logger:Error(State, "SyntaxError", "Unexpected character: %s", Tokenizer.Character)
      Tokenizer:Advance(State, 1)
    end

    ::continue::
  end
end

function Parser:Reset(State)
  Parser.Index = 1
  Parser.Token = {}
end

function Parser:Advance(State, Step)
  Parser.Index = Parser.Index + (Step or 1)
  Parser.Token = State.Tokens[Parser.Index]

  if Parser.Token then
    State.File.Row = Parser.Token.Row
    State.File.Column = Parser.Token.Column
  end

  return Parser.Token
end

function Parser:CheckToken(State, Kind, Value, Offset)
  Offset = Offset or 0

  local Token = State.Tokens[Parser.Index + Offset]

  if not Token then
    return false
  end

  if Kind and Token.Kind ~= Kind then
    return false
  elseif Value and Token.Value ~= Value then
    return false
  end

  return true
end

function Parser:Expect(State, Kind, Value, Increase)
  local Token = Parser.Token

  if not Parser:CheckToken(State, Kind, Value) then
    local EnglishTypes = {
      Ident = "identifier",
      Keyword = "keyword",
      Punct = "punctuation",
      Operator = "operator",
      String = "string",
      Number = "number",
    }

    local Expected = EnglishTypes[Kind] or Kind
    local ExpectedValue = Value
    local Actual = Token and (EnglishTypes[Token.Kind] or Token.Kind) or "EOF"
    local ActualValue = Token and Token.Value or "EOF"

    if Value ~= nil then
      Logger:Error(
        State,
        "SyntaxError",
        "Expected %s '%s' but got %s '%s'",
        Expected,
        ExpectedValue,
        Actual,
        ActualValue
      )
    else
      Logger:Error(State, "SyntaxError", "Expected %s but got %s '%s'", Expected, Actual, ActualValue)
    end
  end

  Parser:Advance(State, Increase or 1)

  return Token
end

function Parser:ParseNameWithType(State)
  local Type = Parser:Expect(State, "Keyword", nil, 1)
  local PointerLevel = 0
  local ArrayDimensions = {}

  while Parser:CheckToken(State, "Operator", "*") do
    PointerLevel = PointerLevel + 1
    Parser:Advance(State, 1)
  end

  local Name = Parser:Expect(State, "Ident", nil, 1)

  while Parser:CheckToken(State, "Punct", "[") do
    Parser:Advance(State, 1)

    local Size = -(1 << 32)

    if not Parser:CheckToken(State, "Punct", "]") then
      Size = Parser:Expect(State, "Number", nil, 1).Value
    end

    Parser:Expect(State, "Punct", "]", 1)

    table.insert(ArrayDimensions, Size)
  end

  return {
    Type = Type.Value,
    Name = Name.Value,
    PointerLevel = PointerLevel,
    ArrayDimensions = ArrayDimensions,
  }
end

function Parser:ParseParameterList(State)
  local Parameters = {}

  Parser:Advance(State, 1)

  if Parser:CheckToken(State, "Keyword", "void") then
    Parser:Advance(State, 1)
    return Parameters
  end

  while not Parser:CheckToken(State, "Punct", ")") do
    local Parameter = Parser:ParseNameWithType(State)

    table.insert(Parameters, Parameter)

    if Parser:CheckToken(State, "Punct", ",") then
      Parser:Advance(State, 1)
    else
      break
    end
  end

  Parser:Expect(State, "Punct", ")", 1)

  return Parameters
end

function Parser:ParseArgumentList(State)
  local Arguments = {}

  Parser:Advance(State, 1)

  while not Parser:CheckToken(State, "Punct", ")") do
    local Argument = Parser.Token

    table.insert(Arguments, Argument)

    Parser:Advance(State, 1)

    if not Parser:CheckToken(State, "Punct", ",") then
      break
    end
  end

  Parser:Expect(State, "Punct", ")", 1)

  return Arguments
end

function Parser:ParseBody(State)
  local Body = {}

  Parser:Expect(State, "Punct", "{", 1)

  while not Parser:CheckToken(State, "Punct", "}") do
    local Ast = Parser:ParseStatement(State)

    table.insert(Body, Ast)
  end

  Parser:Expect(State, "Punct", "}", 1)

  return Body
end

function Parser:ParseFunctionDeclaration(State, Statement)
  Statement.Kind = "FunctionDeclaration"
  Statement.ReturnType = Parser:Expect(State, "Keyword", nil, 1)
  Statement.Name = Parser:Expect(State, "Ident", nil, 1)
  Statement.Parameters = Parser:ParseParameterList(State)
  Statement.Body = Parser:ParseBody(State)
end

function Parser:ParseFunctionCall(State, Statement)
  Statement.Kind = "FunctionCall"
  Statement.Name = Parser:Expect(State, "Ident", nil, 1)
  Statement.Arguments = Parser:ParseArgumentList(State)

  Parser:Expect(State, "Punct", ";", 1)
end

function Parser:ParseReturn(State, Statement)
  Parser:Expect(State, "Keyword", "return", 1)

  Statement.Kind = "Return"
  Statement.Value = Parser:Expect(State, "Number", nil, 1)

  Parser:Expect(State, "Punct", ";", 1)
end

function Parser:ParseStatement(State)
  local Token = Parser.Token
  local Statement = {}

  if Parser:CheckToken(State, "Keyword") then
    if TableHasString(Types, Token.Value) then
      Parser:ParseFunctionDeclaration(State, Statement)
    elseif Token.Value == "return" then
      Parser:ParseReturn(State, Statement)
    end
  elseif Parser:CheckToken(State, "Ident") then
    Parser:ParseFunctionCall(State, Statement)
  else
    Logger:Error(State, "SyntaxError", "Unexpected token '%s'", Parser.Token.Value)
  end

  return Statement
end

function Parser:Parse(State)
  Parser:Advance(State, 0)

  while Parser.Token do
    local Ast = Parser:ParseStatement(State)

    table.insert(State.Ast, Ast)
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
