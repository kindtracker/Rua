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

local Preprocessor = {}
local Tokenizer = {}
local Parser = {}
local AstDesugar = {}
local IrGenerator = {}
local TextIrGenerator = {}
local CodeGenerator = {}
local Logger = _G.Logger

--[[
  Preprocessor:
    Include: Not implemented
    Define: Not implemented
    Macro function-like: Not implemented
    If: Not implemented
    Ifdef: Not implemented
    Ifndef: Not implemented
    Elif: Not implemented
    Else: Not implemented
    Endif: Not implemented
    Error: Not implemented
    Pragma: Not implemented
    Defined: Not implemented
    Sizeof: Not implemented
    String concatenation: Not implemented
    Token concatenation: Not implemented

  Tokenizer:
    Identifiers: Implemented
    Keywords: Implemented
    Punctuation: Implemented
    Operators: Implemented
    Strings: Implemented
    Numbers: Implemented
    Whitespace: Implemented
    Comments: Implemented
    Character literals: Implemented

  Parser:
    Function declaration: Implemented
    Function call: Implemented
    Function parameters: Implemented
    Function arguments: Implemented
    Function body: Implemented
    Return: Implemented
    Expression: Implemented
    Primary expression: Implemented
    Unary operators: Implemented
    Binary operators: Implemented
    Assignment operators: Implemented
    Operator precedence: Implemented
    Parenthesized expressions: Implemented
    Postfix increment/decrement: Implemented
    Array indexing: Implemented
    Structure member access (.): Implemented
    Pointer member access (->): Implemented
    If: Implemented
    Else: Implemented
    Switch: Implemented
    Case: Implemented
    Default: Implemented
    While: Implemented
    Do-while: Implemented
    For: Implemented
    Break: Implemented
    Continue: Implemented
    Goto: Implemented
    Labels: Implemented
    Variable declaration: Implemented
    Variable assignment: Implemented
    Struct declaration: Implemented
    Union declaration: Implemented
    Enum declaration: Implemented
    Typedef: Implemented
    Pointer declaration: Implemented
    Array declaration: Implemented
    Array initialization: Implemented
    Struct initialization: Implemented
    Ternary operator: Implemented
    Comma operator: Implemented
    Cast expressions: Implemented
    Type qualifiers: Implemented
    Storage classes: Implemented
    Variadic functions: Implemented
    Empty statements: Implemented

  AST Desugar:

  IR Generator:
    Function calls: Implemented
    Function references: Not implemented
    String constants: Implemented
    Constant deduplication: Implemented
    Virtual register allocation: Implemented
    Variable lookup: Implemented
    Variable declaration: Implemented
    Variable initialization: Implemented
    Variable assignment: Implemented
    Number literals: Implemented
    Character literals: Implemented
    Binary expressions: Implemented
    Unary expressions: Implemented
    Assignment operators: Implemented
    Array indexing: Implemented
    Structure member access (.): Not implemented
    Pointer member access (->): Not implemented
    Pointer operations: Not implemented
    Array initialization: Not implemented
    Struct initialization: Not implemented
    Function declaration: Not implemented
    Function parameters: Not implemented
    Return: Implemented
    If: Not implemented
    Switch: Not implemented
    While: Not implemented
    Do-while: Not implemented
    For: Not implemented
    Break: Not implemented
    Continue: Not implemented
    Goto: Not implemented
    Labels: Not implemented

  Text IR Generator:
    IR instructions: Implemented
    Constants: Implemented
    Symbols: Implemented

  TODO: Make & and * not unary operators
]]

-- Constants:

local SystemHeaders = {
  "/usr/include/",
}

-- Based on linux-arm32 abi
local PointerWidth = 4
local BaseTypeWidths = {
  char = 1,
  short = 2,
  int = 4,
  long = 8,
  longlong = 8,
  float = 4,
  double = 8,
  longdouble = 16,
  void = 0,
}

local BaseIdent = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_"
local BasePunct = "(){}[]?;,:."
local BaseDigits = "0123456789"
local BaseOperators = "=<>!&|+-~*/^%"
local BaseQuotes = "\"'"
local Whitespace = "\n\t\r "

local EscapeSequences = {
  ["a"] = "\x07",
  ["b"] = "\x08",
  ["e"] = "\x1b",
  ["f"] = "\x0c",
  ["n"] = "\x0a",
  ["r"] = "\x0d",
  ["t"] = "\x09",
  ["v"] = "\v",
  ["\\"] = "\\",
  ["'"] = "'",
  ['"'] = '"',
  ["?"] = "?",
  ["0"] = "\0",
  ["\n"] = "\n",
}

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
  auto = "StorageClass",
  register = "StorageClass",
  static = "StorageClass",
  extern = "StorageClass",
  const = "Qualifier",
  volatile = "Qualifier",
  restrict = "Qualifier",
  char = "Base",
  int = "Base",
  float = "Base",
  double = "Base",
  void = "Base",
  ["_Bool"] = "Base",
  ["_Complex"] = "Specifier",
  ["_Imaginary"] = "Specifier",
  signed = "Specifier",
  unsigned = "Specifier",
  short = "Specifier",
  long = "Specifier",
  enum = "BaseButNonBase",
  struct = "BaseButNonBase",
  union = "BaseButNonBase",
}

local BinaryOperators = {
  ["="] = { 1, true },
  ["+="] = { 1, true },
  ["-="] = { 1, true },
  ["*="] = { 1, true },
  ["/="] = { 1, true },
  ["%="] = { 1, true },
  ["&="] = { 1, true },
  ["|="] = { 1, true },
  ["^="] = { 1, true },
  ["<<="] = { 1, true },
  [">>="] = { 1, true },
  ["||"] = { 2 },
  ["&&"] = { 3 },
  ["|"] = { 4 },
  ["^"] = { 5 },
  ["&"] = { 6 },
  ["=="] = { 7 },
  ["!="] = { 7 },
  ["<"] = { 8 },
  [">"] = { 8 },
  ["<="] = { 8 },
  [">="] = { 8 },
  ["<<"] = { 9 },
  [">>"] = { 9 },
  ["+"] = { 10 },
  ["-"] = { 10 },
  ["*"] = { 11 },
  ["/"] = { 11 },
  ["%"] = { 11 },
}

local UnaryOperators = {
  ["+"] = true,
  ["-"] = true,
  ["!"] = true,
  ["~"] = true,
  ["*"] = true,
  ["&"] = true,
  ["++"] = true,
  ["--"] = true,
}

local function Utf8Char(State, Codepoint)
  if Codepoint < 0 or Codepoint > 0x10FFFF or (Codepoint >= 0xD800 and Codepoint <= 0xDFFF) then
    Logger:Error(State, "SyntaxError", "Invalid Unicode codepoint: %06X", Codepoint)
    return ""
  end

  if Codepoint < 0x80 then
    return string.char(Codepoint)
  elseif Codepoint < 0x800 then
    return string.char(0xC0 + math.floor(Codepoint / 0x40), 0x80 + Codepoint % 0x40)
  elseif Codepoint < 0x10000 then
    return string.char(
      0xE0 + math.floor(Codepoint / 0x1000),
      0x80 + math.floor(Codepoint / 0x40) % 0x40,
      0x80 + Codepoint % 0x40
    )
  else
    return string.char(
      0xF0 + math.floor(Codepoint / 0x40000),
      0x80 + math.floor(Codepoint / 0x1000) % 0x40,
      0x80 + math.floor(Codepoint / 0x40) % 0x40,
      0x80 + Codepoint % 0x40
    )
  end
end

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

function Preprocessor:Reset(State)
  Preprocessor.Index = 1
  Preprocessor.Row = 1
  Preprocessor.Column = 1
  Preprocessor.Character = ""
end

function Preprocessor:Advance(State, Step)
  Step = Step or 1

  local Direction = Step > 0 and 1 or -1
  local OldCharacter = Preprocessor.Character

  Preprocessor.Character = State.File.Content:sub(Preprocessor.Index, Preprocessor.Index)

  for Idx = 1, math.abs(Step) do
    Preprocessor.Character = State.File.Content:sub(Preprocessor.Index, Preprocessor.Index)
    Preprocessor.Index = Preprocessor.Index + Direction

    if Preprocessor.Character == "\n" then
      Preprocessor.Row = Preprocessor.Row + 1
      Preprocessor.Column = 1
    else
      Preprocessor.Column = Preprocessor.Column + 1
    end
  end

  Preprocessor.Character = State.File.Content:sub(Preprocessor.Index, Preprocessor.Index)

  State.File.Row = Preprocessor.Row
  State.File.Column = Preprocessor.Column

  return OldCharacter
end

function Preprocessor:Preprocess(State)
  local NewLine = true
  local NewFile = ""

  Preprocessor:Advance(State, 0)

  while #Preprocessor.Character > 0 do
    if NewLine then
      if Preprocessor.Character == "#" then
        local Start = Preprocessor.Index

        Preprocessor:Advance(State, 1)

        while StringHasLetter(BaseIdent, Preprocessor.Character) do
          Preprocessor:Advance(State, 1)
        end

        local End = Preprocessor.Index - 1
        local Macro = State.File.Content:sub(Start, End)

        while #Preprocessor.Character > 0 and Preprocessor.Character ~= "\n" do
          Preprocessor:Advance(State, 1)
        end
      end

      NewLine = false
    elseif Preprocessor.Character == "/" then
      Preprocessor:Advance(State, 1)

      if Preprocessor.Character == "/" then
        Preprocessor:Advance(State, 1)

        while #Preprocessor.Character > 0 and Preprocessor.Character ~= "\n" do
          Preprocessor:Advance(State, 1)
        end
      elseif Preprocessor.Character == "*" then
        Preprocessor:Advance(State, 1)

        while #Preprocessor.Character > 0 do
          local FirstStep = false

          if Preprocessor.Character == "*" then
            FirstStep = true
          else
            FirstStep = false
          end

          Preprocessor:Advance(State, 1)

          if FirstStep and Preprocessor.Character == "/" then
            Preprocessor:Advance(State, 1)

            break
          end
        end
      else
        NewFile = NewFile .. "/"
        NewLine = false
      end
    else
      if Preprocessor.Character == "\n" then
        NewLine = true
      else
        NewLine = false
      end

      NewFile = NewFile .. Preprocessor.Character

      Preprocessor:Advance(State, 1)
    end

    ::continue::
  end

  State.File.Content = NewFile
end

function Tokenizer:Reset(State)
  Preprocessor:Reset(State)

  Tokenizer.Index = 1
  Tokenizer.Row = 1
  Tokenizer.Column = 1
  Tokenizer.Character = ""
end

function Tokenizer:Advance(State, Step)
  Step = Step or 1

  local Direction = Step > 0 and 1 or -1
  local OldCharacter = Tokenizer.Character

  Tokenizer.Character = State.File.Content:sub(Tokenizer.Index, Tokenizer.Index)

  for Idx = 1, math.abs(Step) do
    Tokenizer.Character = State.File.Content:sub(Tokenizer.Index, Tokenizer.Index)
    Tokenizer.Index = Tokenizer.Index + Direction

    if Tokenizer.Character == "\n" then
      Tokenizer.Row = Tokenizer.Row + Direction
      Tokenizer.Column = 1

      if Direction < 0 then
        local Position = Tokenizer.Index - 2

        while Position > 0 do
          local Character = State.File.Content:sub(Position, Position)

          if Character == "\n" then
            break
          end

          Tokenizer.Column = Tokenizer.Column + 1
          Position = Position - 1
        end
      end
    else
      Tokenizer.Column = Tokenizer.Column + Direction
    end
  end

  State.File.Row = Tokenizer.Row
  State.File.Column = Tokenizer.Column

  return OldCharacter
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
  Preprocessor:Preprocess(State)

  if Rua._DevMode then
    local FilePtr = io.open("Dev/Preprocessed.c", "w")

    FilePtr:write(State.File.Content)
    FilePtr:close()
  end

  Tokenizer:Advance(State, 0)

  while #Tokenizer.Character > 0 do
    if StringHasLetter(Whitespace, Tokenizer.Character) then
      Tokenizer:Advance(State, 1)

      goto continue
    elseif StringHasLetter(BaseIdent, Tokenizer.Character) then
      local Start = Tokenizer.Index - 1

      while StringHasLetter(BaseIdent .. BaseDigits, Tokenizer.Character) do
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

      if Tokenizer.Character == "." then
        local Next = State.File.Content:sub(Tokenizer.Index, Tokenizer.Index + 1)

        if Next == ".." then
          Tokenizer:NewToken(State, "Ident", "...")
          Tokenizer:Advance(State, 3)
        else
          Tokenizer:NewToken(State, "Punct", ".")
          Tokenizer:Advance(State, 1)
        end
      else
        Tokenizer:NewToken(State, "Punct", Punct)
        Tokenizer:Advance(State, 1)
      end
    elseif StringHasLetter(BaseOperators, Tokenizer.Character) then
      local Operator = Tokenizer.Character
      local Kind = "Operator"

      Tokenizer:Advance(State, 1)

      if
        (StringHasLetter(BaseOperators, Tokenizer.Character) or Tokenizer.Character == ">")
        and not StringHasLetter("*&", Tokenizer.Character)
      then
        Operator = Operator .. Tokenizer.Character

        if Tokenizer.Character == ">" then
          Kind = "Punct"
        end
      else
        Tokenizer:Advance(State, -1)
      end

      Tokenizer:NewToken(State, Kind, Operator)
      Tokenizer:Advance(State, 1)
    elseif StringHasLetter(BaseQuotes, Tokenizer.Character) then
      local Quote = Tokenizer:Advance(State, 1)
      local Start = Tokenizer.Index - 1
      local String = ""

      while Tokenizer.Character ~= Quote do
        if Tokenizer.Character == "\\" then
          Tokenizer:Advance(State, 1)

          local Escape = Tokenizer.Character
          local Character = EscapeSequences[Escape]

          if Escape:match("[0-7]") then
            local Digits = State.File.Content:sub(Tokenizer.Index - 1):match("^[0-7][0-7]?[0-7]?")
            local Number = tonumber(Digits, 8)

            if Number > 255 then
              Logger:Error(State, "SyntaxError", "Octal escape out of range: \\%s", Digits)
            end

            Character = string.char(Number)
            Tokenizer:Advance(State, #Digits)
          elseif Escape == "x" then
            local Digits = State.File.Content:sub(Tokenizer.Index):match("^%x+")

            if not Digits then
              Logger:Error(State, "SyntaxError", "Invalid hexadecimal escape sequence")
            end

            local Number = tonumber(Digits, 16)

            if Number > 255 then
              Logger:Error(State, "SyntaxError", "Hexadecimal escape out of range: %s", Digits)
            end

            Character = string.char(Number)
            Tokenizer:Advance(State, #Digits)
          elseif Escape == "u" or Escape == "U" then
            local Length = Escape == "u" and 4 or 8
            local Digits = State.File.Content:sub(Tokenizer.Index, Tokenizer.Index + Length - 1)

            if #Digits ~= Length or not Digits:match("^%x+$") then
              Logger:Error(State, "SyntaxError", "Invalid Unicode escape sequence")
            end

            Character = Utf8Char(State, tonumber(Digits, 16))
            Tokenizer:Advance(State, Length)
          end

          if not Character then
            Logger:Error(State, "SyntaxError", "Invalid escape sequence: \\%s", Escape)
          end

          String = String .. Character
        else
          String = String .. Tokenizer.Character
        end

        Tokenizer:Advance(State, 1)

        if #Tokenizer.Character <= 0 or Tokenizer.Character == "\n" then
          Logger:Error(State, "SyntaxError", "Unterminated string")
          break
        end
      end

      Tokenizer:Advance(State, -1)
      local End = Tokenizer.Index - 1

      local IsCharacter = Quote == "'"

      Tokenizer:NewToken(State, IsCharacter and "Character" or "String", String)
      Tokenizer:Advance(State, 2)
    elseif StringHasLetter(BaseDigits, Tokenizer.Character) then
      local Start = Tokenizer.Index - 1
      local Base = 10
      local HasDot = false
      local HasExponent = false

      if Tokenizer.Character == "0" then
        Tokenizer:Advance(State, 1)

        if Tokenizer.Character:lower() == "x" then
          Base = 16
          Tokenizer:Advance(State, 1)
        elseif Tokenizer.Character:lower() == "b" then
          Base = 2
          Tokenizer:Advance(State, 1)
        end
      end

      local Digits = 0

      if Base == 10 and State.File.Content:sub(Start, Start) == "0" then
        Digits = 1
      end

      while #Tokenizer.Character > 0 do
        local Valid = StringHasLetter(BaseDigits, Tokenizer.Character)

        if Base == 16 then
          Valid = Valid or StringHasLetter("abcdefABCDEF", Tokenizer.Character)
        elseif Base == 2 then
          Valid = Tokenizer.Character == "0" or Tokenizer.Character == "1"
        end

        if Valid then
          Digits = Digits + 1
        elseif Base == 10 and Tokenizer.Character == "." and not HasDot and not HasExponent then
          HasDot = true
        elseif Base == 10 and StringHasLetter("eE", Tokenizer.Character) and not HasExponent then
          HasExponent = true
          Tokenizer:Advance(State, 1)

          if StringHasLetter("+-", Tokenizer.Character) then
            Tokenizer:Advance(State, 1)
          end

          if not StringHasLetter(BaseDigits, Tokenizer.Character) then
            Logger:Error(State, "SyntaxError", "Invalid number exponent")
          end
        else
          break
        end

        Tokenizer:Advance(State, 1)
      end

      if Digits == 0 then
        Logger:Error(State, "SyntaxError", "Invalid number literal")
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
  State.Typedefs = State.Typedefs or {}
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

function Parser:ParsePrimary(State)
  local Token = Parser.Token

  if not Token then
    Logger:Error(State, "SyntaxError", "Expected expression")
    return nil
  end

  if Token.Kind == "Punct" and Token.Value == "{" then
    return Parser:ParseInitializerList(State)
  end

  if Parser:CheckToken(State, "Punct", ".") then
    Parser:Advance(State, 1)

    if Parser.Token.Kind == "Ident" then
      local Name = Parser.Token

      Parser:Advance(State, 1)
      Parser:Expect(State, "Operator", "=", 1)

      return {
        Kind = "Ident",
        Name = Name,
        Value = Parser:ParseExpression(State),
      }
    else
      Logger:Error(State, "SyntaxError", "Unexpected token '%s' in expression", Parser.Token.Value)
    end
  end

  if TableHasString({ "Number", "String", "Character" }, Token.Kind) then
    Parser:Advance(State, 1)

    return { Kind = Token.Kind .. "Literal", Value = Token.Value }
  elseif Token.Kind == "Ident" then
    Parser:Advance(State, 1)

    return { Kind = "Ident", Name = Token.Value }
  elseif Token.Kind == "Punct" and Token.Value == "(" then
    Parser:Advance(State, 1)

    if
      (Parser:CheckToken(State, "Keyword") and Types[Parser.Token.Value])
      or Parser:CheckToken(State, "Operator", "*")
    then
      local Type = Parser:ParseType(State)
      Parser:Expect(State, "Punct", ")", 1)

      return {
        Kind = "CastExpression",
        Type = Type,
        Value = Parser:ParseExpression(State, 12),
      }
    end

    local Expression = Parser:ParseExpression(State)
    Parser:Expect(State, "Punct", ")", 1)

    return Expression
  elseif Token.Kind == "Operator" and UnaryOperators[Token.Value] then
    Parser:Advance(State, 1)

    return {
      Kind = "UnaryExpression",
      Operator = Token.Value,
      Value = Parser:ParseExpression(State, 12),
      Prefix = true,
    }
  elseif Token.Kind == "Keyword" and Token.Value == "sizeof" then
    Parser:Advance(State, 1)

    return {
      Kind = "SizeofExpression",
      Value = Parser:ParseExpression(State, 12),
    }
  elseif
    (Token.Kind == "Keyword" and Types[Token.Value])
    or (Token.Kind == "Operator" and StringHasLetter("*&", Token.Value))
  then
    local Type = Parser:ParseType(State)

    return {
      Kind = "CastExpression",
      Value = Type,
    }
  end

  Logger:Error(State, "SyntaxError", "Unexpected token '%s' in expression", Token.Value)
  return nil
end

function Parser:ParseExpression(State, MinPrecedence, IsName)
  IsName = IsName or false

  MinPrecedence = MinPrecedence or 1

  local Left = Parser:ParsePrimary(State)

  while Parser.Token do
    local Token = Parser.Token

    if Token.Kind == "Punct" then
      if Token.Value == "(" and not IsName then
        Parser:Advance(State, 1)

        Token = Parser.Token

        if Parser:CheckToken(State, "Keyword") and TableHasString(Types, Token.Value) then
          Parser:Advance(State, -1)
          return Left
        end

        Parser:Advance(State, -1)

        local Arguments = Parser:ParseArgumentList(State)

        Left = {
          Kind = "FunctionCall",
          Name = Left,
          Arguments = Arguments,
        }
      elseif Token.Value == "[" then
        if debug.getinfo(2).name == "ParseNameWithType" then
          Parser:Advance(State, -1)
          return Left
        end

        Parser:Advance(State, 1)

        local Index = Parser:ParseExpression(State)

        Parser:Expect(State, "Punct", "]", 1)

        Left = { Kind = "IndexExpression", Object = Left, Index = Index }
      elseif TableHasString({ ".", "->" }, Token.Value) then
        Parser:Advance(State, 1)

        Left = {
          Kind = "MemberExpression",
          Object = Left,
          Member = Parser:Expect(State, "Ident", nil, 1).Value,
          Arrow = Token.Value == "->",
        }
      elseif
        Token.Value == ","
        and (
          not TableHasString(
            { "ParseEnumDeclaration", "ParseArgumentList", "ParseParameterList" },
            debug.getinfo(2).name
          )
        )
      then
        Parser:Advance(State, 1)

        local RightExpression = Parser:ParseExpression(State)

        Left = {
          Kind = "CommaExpression",
          Left = Left,
          Right = RightExpression,
        }
      elseif Token.Value == "?" and MinPrecedence <= 2 then
        Parser:Advance(State, 1)

        local LeftExpression = Parser:ParseExpression(State)

        Parser:Expect(State, "Punct", ":", 1)

        local RightExpression = Parser:ParseExpression(State)

        Left = {
          Kind = "TernaryExpression",
          Left = LeftExpression,
          Right = RightExpression,
          Condition = Left,
        }
      else
        break
      end
    elseif Token.Kind == "Operator" and (Token.Value == "++" or Token.Value == "--") then
      Left = {
        Kind = "UnaryExpression",
        Operator = Token.Value,
        Value = Left,
        Prefix = false,
      }
      Parser:Advance(State, 1)
    else
      local Info = Token.Kind == "Operator" and BinaryOperators[Token.Value]

      if not Info or Info[1] < MinPrecedence then
        break
      end

      Parser:Advance(State, 1)

      Left = {
        Kind = Info[1] == 1 and "VariableAssign" or "BinaryExpression",
        Operator = Token.Value,
        [Info[1] ~= 1 and "Left" or "Name"] = Left,
        [Info[1] ~= 1 and "Right" or "Value"] = Parser:ParseExpression(State, Info[2] and Info[1] or Info[1] + 1),
      }
    end
  end

  return Left
end

function Parser:ParseType(State)
  local BaseType
  local Specifiers = {}
  local Qualifiers = {}
  local StorageClasses = {}
  local PointerLevel = 0

  while
    (Parser:CheckToken(State, "Keyword") and Types[Parser.Token.Value])
    or (Parser:CheckToken(State, "Ident") and State.Typedefs[Parser.Token.Value])
    or Parser:CheckToken(State, "Operator", "*")
  do
    local TypeName = Parser.Token
    local Value = TypeName.Value
    local Category = Types[Value]

    if State.Typedefs[Value] then
      BaseType = {
        Kind = "Typedef",
        Name = TypeName,
        Type = State.Typedefs[TypeName.Value],
      }

      Parser:Advance(State, 1)
      goto continue
    end

    if Value == "*" then
      PointerLevel = PointerLevel + 1
    elseif Category == "BaseButNonBase" then
      if BaseType then
        Logger:Error(State, "SyntaxError", "Conflicting type specifiers")
      end

      BaseType = Value
      Parser:Advance(State, 1)

      local TypeName

      if Parser:CheckToken(State, "Ident") then
        TypeName = Parser:Expect(State, "Ident", nil, 1)
      end

      BaseType = {
        Kind = Value,
        Name = TypeName,
      }

      goto continue
    elseif Category == "Base" then
      if BaseType then
        Logger:Error(
          State,
          "SyntaxError",
          "Conflicting type specifiers: '%s' cannot be combined with '%s'",
          BaseType,
          Value
        )
      end

      BaseType = Value
    elseif Category == "Specifier" then
      table.insert(Specifiers, Value)
    elseif Category == "Qualifier" then
      table.insert(Qualifiers, Value)
    elseif Category == "StorageClass" then
      table.insert(StorageClasses, Value)
    end

    Parser:Advance(State, 1)

    ::continue::
  end

  if not BaseType then
    BaseType = "int"
  end

  return {
    BaseType = BaseType,
    Specifiers = Specifiers,
    Qualifiers = Qualifiers,
    StorageClasses = StorageClasses,
    PointerLevel = PointerLevel,
  }
end

function Parser:ParseNameWithType(State)
  local Type = Parser:ParseType(State)
  local ArrayDimensions = {}
  local PointerLevel = 0

  while Parser:CheckToken(State, "Operator", "*") do
    PointerLevel = PointerLevel + 1
    Parser:Advance(State, 1)
  end

  local Name

  if Parser:CheckToken(State, "Ident") then
    Name = Parser.Token.Value

    Parser:Advance(State, 1)
  end

  Type.PointerLevel = Type.PointerLevel + PointerLevel

  while Parser:CheckToken(State, "Punct", "[") do
    Parser:Advance(State, 1)

    local Size = "NotDefined"

    if not Parser:CheckToken(State, "Punct", "]") then
      Size = Parser:ParseExpression(State)
    end

    Parser:Expect(State, "Punct", "]", 1)

    table.insert(ArrayDimensions, Size)
  end

  Type.ArrayDimensions = ArrayDimensions

  return {
    Type = Type,
    Name = Name,
  }
end

function Parser:ParseParameterList(State)
  local Parameters = {}

  Parser:Expect(State, "Punct", "(", 1)

  if Parser:CheckToken(State, "Keyword", "void") then
    Parser:Advance(State, 1)
    Parser:Expect(State, "Punct", ")", 1)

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

  Parser:Expect(State, "Punct", "(", 1)

  while not Parser:CheckToken(State, "Punct", ")") do
    local Argument = Parser:ParseExpression(State)

    table.insert(Arguments, Argument)

    if not Parser:CheckToken(State, "Punct", ",") then
      break
    end

    Parser:Advance(State, 1)
  end

  Parser:Expect(State, "Punct", ")", 1)

  return Arguments
end

function Parser:ParseInitializer(State)
  if Parser:CheckToken(State, "Punct", "{") then
    return Parser:ParseInitializerList(State)
  end

  return Parser:ParseExpression(State)
end

function Parser:ParseInitializerList(State)
  local Values = {}

  Parser:Expect(State, "Punct", "{", 1)

  while not Parser:CheckToken(State, "Punct", "}") do
    local Value = Parser:ParseInitializer(State)

    table.insert(Values, Value)

    if not Parser:CheckToken(State, "Punct", ",") then
      break
    end

    Parser:Advance(State, 1)
  end

  Parser:Expect(State, "Punct", "}", 1)

  return {
    Kind = "InitializerList",
    Values = Values,
  }
end

function Parser:ParseBody(State)
  local Body = {}

  Parser:Expect(State, "Punct", "{", 1)

  while not Parser:CheckToken(State, "Punct", "}") do
    local PreviousIndex = Parser.Index
    local Ast = Parser:ParseStatement(State)

    if Parser.Index == PreviousIndex then
      Logger:Error(State, "SyntaxError", "Parser made no progress")
      break
    end

    table.insert(Body, Ast)
  end

  Parser:Expect(State, "Punct", "}", 1)

  return Body
end

function Parser:ParseFunctionDeclaration(State, Statement)
  Statement.Kind = "FunctionDeclaration"
  Statement.ReturnType = Parser:ParseType(State)
  Statement.Name = Parser:ParseExpression(State, nil, true)
  Statement.Parameters = Parser:ParseParameterList(State)
  Statement.Body = Parser:ParseBody(State)
end

function Parser:ParseReturn(State, Statement)
  Parser:Expect(State, "Keyword", "return", 1)

  Statement.Kind = "Return"
  Statement.Value = Parser:ParseExpression(State)

  Parser:Expect(State, "Punct", ";", 1)
end

function Parser:ParseIf(State, Statement)
  Parser:Expect(State, "Keyword", "if", 1)

  Statement.Kind = "If"

  Parser:Expect(State, "Punct", "(", 1)

  Statement.Condition = Parser:ParseExpression(State)

  Parser:Expect(State, "Punct", ")", 1)

  if Parser:CheckToken(State, "Punct", "{") then
    Statement.Body = Parser:ParseBody(State)
  else
    Statement.Body = { Parser:ParseStatement(State) }
  end

  if Parser:CheckToken(State, "Keyword", "else") then
    Parser:Advance(State, 1)

    if Parser:CheckToken(State, "Punct", "{") then
      Statement.Else = Parser:ParseBody(State)
    else
      Statement.Else = { Parser:ParseStatement(State) }
    end
  end
end

function Parser:ParseWhile(State, Statement)
  Parser:Expect(State, "Keyword", "while", 1)

  Statement.Kind = "While"
  Statement.Condition = Parser:ParseExpression(State)

  if Parser:CheckToken(State, "Punct", "{") then
    Statement.Body = Parser:ParseBody(State)
  else
    Statement.Body = { Parser:ParseStatement(State) }
  end
end

function Parser:ParseDoWhile(State, Statement)
  Parser:Expect(State, "Keyword", "do")

  Statement.Kind = "DoWhile"
  Statement.Body = Parser:ParseBody(State)

  Parser:Expect(State, "Keyword", "while", 1)

  Statement.Condition = Parser:ParseExpression(State)

  Parser:Expect(State, "Punct", ";", 1)
end

function Parser:ParseBreak(State, Statement)
  Parser:Expect(State, "Keyword", "break", 1)

  Statement.Kind = "Break"

  Parser:Expect(State, "Punct", ";", 1)
end

function Parser:ParseContinue(State, Statement)
  Parser:Expect(State, "Keyword", "continue", 1)

  Statement.Kind = "Continue"

  Parser:Expect(State, "Punct", ";", 1)
end

function Parser:ParseFor(State, Statement)
  Parser:Expect(State, "Keyword", "for", 1)
  Parser:Expect(State, "Punct", "(", 1)

  Statement.Kind = "For"
  Statement.Initialization = Parser:ParseStatement(State)
  Statement.Condition = Parser:ParseExpression(State)

  Parser:Expect(State, "Punct", ";", 1)

  Statement.Increment = Parser:ParseExpression(State)

  Parser:Expect(State, "Punct", ")", 1)

  if Parser:CheckToken(State, "Punct", "{") then
    Statement.Body = Parser:ParseBody(State)
  else
    Statement.Body = { Parser:ParseStatement(State) }
  end
end

function Parser:ParseStructDeclaration(State, Statement, IsTypedef)
  Parser:Expect(State, "Keyword", "struct", 1)

  Statement.Kind = "StructDeclaration"
  Statement.Fields = {}

  if Parser:CheckToken(State, "Ident") then
    Statement.Name = Parser.Token
    Parser:Advance(State, 1)
  end

  Parser:Expect(State, "Punct", "{", 1)

  while Parser:CheckToken(State, "Keyword") and Types[Parser.Token.Value] do
    local Field = Parser:ParseNameWithType(State)
    table.insert(Statement.Fields, Field)
    Parser:Expect(State, "Punct", ";", 1)
  end

  Parser:Expect(State, "Punct", "}", 1)

  if IsTypedef then
    Statement.Alias = Parser:Expect(State, "Ident", nil, 1)
  end

  Parser:Expect(State, "Punct", ";", 1)
end

function Parser:ParseEnumDeclaration(State, Statement, IsTypedef)
  Parser:Expect(State, "Keyword", "enum", 1)

  Statement.Kind = "EnumDeclaration"
  Statement.Fields = {}

  if Parser:CheckToken(State, "Ident") then
    Statement.Name = Parser.Token

    Parser:Advance(State, 1)
  end

  Parser:Expect(State, "Punct", "{", 1)

  while Parser:CheckToken(State, "Ident") do
    local Field = Parser.Token

    table.insert(Statement.Fields, Field)

    Parser:Advance(State, 1)

    if Parser:CheckToken(State, "Punct", ",") then
      Parser:Advance(State, 1)
    elseif Parser:CheckToken(State, "Operator", "=") then
      Parser:Advance(State, 1)

      Field.Value = Parser:ParseExpression(State)

      if Parser:CheckToken(State, "Punct", ",") then
        Parser:Advance(State, 1)
      end
    else
      if Parser:CheckToken(State, "Punct", "}") then
        break
      else
        Parser:Expect(State, "Punct", "}")
      end
    end
  end

  Parser:Expect(State, "Punct", "}", 1)

  if IsTypedef then
    Statement.Alias = Parser:Expect(State, "Ident", nil, 1)
  end

  Parser:Expect(State, "Punct", ";", 1)
end

function Parser:ParseUnionDeclaration(State, Statement, IsTypedef)
  Parser:Expect(State, "Keyword", "union", 1)

  Statement.Kind = "UnionDeclaration"
  Statement.Fields = {}

  if Parser:CheckToken(State, "Ident") then
    Statement.Name = Parser.Token

    Parser:Advance(State, 1)
  end

  Parser:Expect(State, "Punct", "{", 1)

  while Parser:CheckToken(State, "Keyword") and Types[Parser.Token.Value] do
    local Field = Parser:ParseNameWithType(State)

    table.insert(Statement.Fields, Field)

    Parser:Expect(State, "Punct", ";", 1)
  end

  Parser:Expect(State, "Punct", "}", 1)

  if IsTypedef then
    Statement.Alias = Parser:Expect(State, "Ident", nil, 1)
  end

  Parser:Expect(State, "Punct", ";", 1)
end

function Parser:ParseVariableDeclaration(State, Statement)
  local Name = Parser:ParseNameWithType(State)

  Statement.Kind = "VariableDeclaration"
  Statement.Name = Name.Name
  Statement.Type = Name.Type

  if Parser:CheckToken(State, "Operator", "=") then
    Parser:Advance(State, 1)
    Statement.Value = Parser:ParseExpression(State)
  end

  Parser:Expect(State, "Punct", ";", 1)
end

function Parser:ParseSwitch(State, Statement)
  Parser:Expect(State, "Keyword", "switch", 1)

  Statement.Kind = "Switch"

  Parser:Expect(State, "Punct", "(", 1)

  Statement.Condition = Parser:ParseExpression(State)

  Parser:Expect(State, "Punct", ")", 1)

  Statement.Body = Parser:ParseBody(State)
end

function Parser:ParseCase(State, Statement)
  Parser:Expect(State, "Keyword", "case", 1)

  Statement.Kind = "Case"
  Statement.Condition = Parser:ParseExpression(State)

  Parser:Expect(State, "Punct", ":", 1)
end

function Parser:ParseDefault(State, Statement)
  Parser:Expect(State, "Keyword", "default", 1)
  Parser:Expect(State, "Punct", ":", 1)

  Statement.Kind = "Default"
end

function Parser:ParseGoto(State, Statement)
  Parser:Expect(State, "Keyword", "goto", 1)

  Statement.Kind = "Goto"
  Statement.Target = Parser:Advance(State, 1)

  Parser:Expect(State, "Punct", ";", 1)
end

function Parser:ParseLabel(State, Statement)
  Statement.Kind = "Label"
  Statement.Name = Parser:Expect(State, "Ident", nil, 1)

  Parser:Expect(State, "Punct", ":", 1)
end

function Parser:ParseTypedef(State, Statement)
  Parser:Expect(State, "Keyword", "typedef", 1)

  Statement.Kind = "Typedef"

  if Parser:CheckToken(State, "Keyword") and TableHasString({ "struct", "union", "enum" }, Parser.Token.Value) then
    local Kind = Parser.Token.Value
    local Type = {}

    if Kind == "struct" then
      Parser:ParseStructDeclaration(State, Type, true)
    elseif Kind == "union" then
      Parser:ParseUnionDeclaration(State, Type, true)
    else
      Parser:ParseEnumDeclaration(State, Type, true)
    end

    Statement.Type = Type
    Statement.Name = Type.Alias
    State.Typedefs[Statement.Name] = Statement.Type
  else
    Statement.Type = Parser:ParseType(State)
    Statement.Name = Parser:Expect(State, "Ident", nil, 1)
    State.Typedefs[Statement.Name] = Statement.Type

    Parser:Expect(State, "Punct", ";", 1)
  end
end

function Parser:ParseStatement(State)
  local Token = Parser.Token
  local Statement = {}

  if Parser:CheckToken(State, "Keyword") then
    if TableHasString({ "struct", "enum", "union" }, Parser.Token.Value) then
      local FirstToken = Parser.Token
      local Start = Parser.Index

      Parser:Advance(State, 1)

      if Parser:CheckToken(State, "Ident") then
        Parser:Advance(State, 1)
      end

      if Parser:CheckToken(State, "Punct", "{") then
        Parser.Index = Start
        Parser:Advance(State, 0)

        if FirstToken.Value == "struct" then
          Parser:ParseStructDeclaration(State, Statement)
        elseif FirstToken.Value == "enum" then
          Parser:ParseEnumDeclaration(State, Statement)
        elseif FirstToken.Value == "union" then
          Parser:ParseUnionDeclaration(State, Statement)
        end
      else
        Parser.Index = Start
        Parser:Advance(State, 0)

        Parser:ParseVariableDeclaration(State, Statement)
      end
    elseif Types[Token.Value] ~= nil then
      local Offset = 1

      while Parser:CheckToken(State, "Operator", "*", Offset) do
        Offset = Offset + 1
      end

      Offset = Offset + 1

      if Parser:CheckToken(State, "Punct", "(", Offset) then
        Parser:ParseFunctionDeclaration(State, Statement)
      else
        Parser:ParseVariableDeclaration(State, Statement)
      end
    elseif Token.Value == "return" then
      Parser:ParseReturn(State, Statement)
    elseif Token.Value == "if" then
      Parser:ParseIf(State, Statement)
    elseif Token.Value == "while" then
      Parser:ParseWhile(State, Statement)
    elseif Token.Value == "do" then
      Parser:ParseDoWhile(State, Statement)
    elseif Token.Value == "break" then
      Parser:ParseBreak(State, Statement)
    elseif Token.Value == "continue" then
      Parser:ParseContinue(State, Statement)
    elseif Token.Value == "for" then
      Parser:ParseFor(State, Statement)
    elseif Token.Value == "switch" then
      Parser:ParseSwitch(State, Statement)
    elseif Token.Value == "case" then
      Parser:ParseCase(State, Statement)
    elseif Token.Value == "default" then
      Parser:ParseDefault(State, Statement)
    elseif Token.Value == "goto" then
      Parser:ParseGoto(State, Statement)
    elseif Token.Value == "typedef" then
      Parser:ParseTypedef(State, Statement)
    end
  elseif Parser:CheckToken(State, "Ident") then
    Parser:Advance(State, 1)

    if State.Typedefs[Token.Value] then
      Parser:Advance(State, -1)

      Parser:ParseVariableDeclaration(State, Statement)
    elseif Parser:CheckToken(State, "Punct", ":") then
      Parser:Advance(State, -1)
      Parser:ParseLabel(State, Statement)
    else
      Parser:Advance(State, -1)

      local Expression = Parser:ParseExpression(State)

      Statement = Expression

      Parser:Expect(State, "Punct", ";", 1)
    end
  elseif Parser:CheckToken(State, "Punct", ";") then
    Parser:Advance(State, 1)
  else
    Logger:Error(State, "SyntaxError", "Expected statement")
  end

  return Statement
end

function Parser:Parse(State)
  Parser:Advance(State, 0)

  while Parser.Token do
    local PreviousIndex = Parser.Index
    local Ast = Parser:ParseStatement(State)

    if Parser.Index == PreviousIndex then
      Logger:Error(State, "SyntaxError", "Parser made no progress")
      break
    end

    table.insert(State.Ast, Ast)
  end
end

function AstDesugar:DesugarAst(State, Ast)
  return Ast --
end

function IrGenerator:Reset(State)
  IrGenerator.Ir = {}
  IrGenerator.Program = {}
  IrGenerator.Constants = {}
  IrGenerator.Symbols = {}
  IrGenerator.Label = 1
  IrGenerator.NextLabelId = 2
  IrGenerator.NextVirtualRegister = 2
end

function IrGenerator:NewComment(State, Comment)
  IrGenerator.Ir = {
    "Comment",
    Comment,
  }
  IrGenerator:NewIr(State)
end

function IrGenerator:NewIr(State)
  IrGenerator.Ir[0] = IrGenerator.Label

  table.insert(IrGenerator.Program, IrGenerator.Ir)

  IrGenerator.Ir = {}
end

function IrGenerator:NewConstant(State, Constant)
  for Id, Value in ipairs(IrGenerator.Constants) do
    if Value == Constant then
      return "g_" .. tostring(Id)
    end
  end

  table.insert(IrGenerator.Constants, Constant)

  return "g_" .. tostring(#IrGenerator.Constants)
end

function IrGenerator:NewVirtualRegister(State)
  local Register = IrGenerator.NextVirtualRegister - 1

  IrGenerator.NextVirtualRegister = Register + 2

  return "v_r" .. Register
end

function IrGenerator:FindVariable(State, Ast)
  if not TableHasString({ "Ident" }, Ast.Kind) then
    local Variable, IsPointer = IrGenerator:Generate(State, Ast)

    return {
      Type = "Expression",
      Register = Variable,
    }, IsPointer
  end

  local Name = Ast.Name or Ast
  local Variable = IrGenerator.Symbols[Name]

  return Variable
end

function IrGenerator:GetAlignment(State, Type)
  if Type.PointerLevel > 0 then
    return PointerAlignment
  end

  if Type.Kind == "StructDeclaration" or Type.Kind == "UnionDeclaration" then
    local Alignment = 1

    for _, Field in ipairs(Type.Fields) do
      Alignment = math.max(Alignment, IrGenerator:GetAlignment(State, Field.Type))
    end

    return Alignment
  end

  local Info = BaseTypeWidths[Type.BaseType]
  return Info.Alignment
end

function IrGenerator:GetWidth(State, Type)
  if Type.PointerLevel > 0 then
    return PointerWidth
  end

  if Type.Kind == "StructDeclaration" then
    local Width = 0
    local MaxAlignment = 1

    for _, Field in ipairs(Type.Fields) do
      local FieldWidth = IrGenerator:GetWidth(State, Field.Type)
      local Alignment = IrGenerator:GetAlignment(State, Field.Type)

      Width = math.ceil(Width / Alignment) * Alignment
      Width = Width + FieldWidth
      MaxAlignment = math.max(MaxAlignment, Alignment)
    end

    return math.ceil(Width / MaxAlignment) * MaxAlignment
  end

  if Type.Kind == "UnionDeclaration" then
    local Width = 0
    local MaxAlignment = 1

    for _, Field in ipairs(Type.Fields) do
      local FieldWidth = IrGenerator:GetWidth(State, Field.Type)
      local Alignment = IrGenerator:GetAlignment(State, Field.Type)

      Width = math.max(Width, FieldWidth)
      MaxAlignment = math.max(MaxAlignment, Alignment)
    end

    return math.ceil(Width / MaxAlignment) * MaxAlignment
  end

  if Type.Kind == "EnumDeclaration" then
    return BaseTypeWidths.int
  end

  local BaseType = Type.BaseType
  local Specifiers = Type.Specifiers or {}

  if BaseType == "int" then
    local LongCount = 0

    for _, Specifier in ipairs(Specifiers) do
      if Specifier == "long" then
        LongCount = LongCount + 1
      elseif Specifier == "short" then
        return BaseTypeWidths.short
      end
    end

    if LongCount >= 1 then
      return LongCount >= 2 and BaseTypeWidths.longlong or BaseTypeWidths.long
    end
  elseif BaseType == "double" then
    for _, Specifier in ipairs(Specifiers) do
      if Specifier == "long" then
        return BaseTypeWidths.longdouble
      end
    end
  end

  return BaseTypeWidths[BaseType] or 0
end

function IrGenerator:GetElementWidth(State, Type)
  if Type.PointerLevel > 0 then
    local ElementType = {
      BaseType = Type.BaseType,
      Specifiers = Type.Specifiers,
      PointerLevel = Type.PointerLevel - 1,
      ArrayDimensions = {},
    }

    return IrGenerator:GetWidth(State, ElementType)
  end

  return IrGenerator:GetWidth(State, Type)
end

function IrGenerator:GenerateValue(State, Ast)
  local Register, IsPointer = IrGenerator:Generate(State, Ast)

  if not IsPointer then
    return Register
  end

  local ResultRegister = IrGenerator:NewVirtualRegister(State)

  IrGenerator.Ir = {
    "ldr",
    ResultRegister,
    Register,
  }
  IrGenerator:NewIr(State)

  return ResultRegister
end

function IrGenerator:Generate(State, Ast)
  IrGenerator:NewComment(State, Ast.Kind)

  if Ast.Kind == "FunctionCall" then
    local FunctionPointer = IrGenerator:Generate(State, Ast.Name)

    local ReturnRegister = IrGenerator:NewVirtualRegister(State)
    local ArgumentRegisters = {}

    for _, Argument in ipairs(Ast.Arguments) do
      local Register = IrGenerator:NewVirtualRegister(State)
      local Value, IsPointer = IrGenerator:GenerateValue(State, Argument)

      IrGenerator.Ir = {
        "mov",
        Register,
        Value,
      }

      IrGenerator:NewIr(State)
      table.insert(ArgumentRegisters, Register)
    end

    IrGenerator.Ir = {
      "call",
      FunctionPointer,
      ReturnRegister,
      unpack(ArgumentRegisters),
    }

    IrGenerator:NewIr(State)

    return ResultRegister
  elseif Ast.Kind == "VariableDeclaration" then
    local Register = IrGenerator:NewVirtualRegister(State)

    if IrGenerator.Symbols[Ast.Name] then
      Logger:Error(State, "SyntaxError", "Redeclaration of variable '%s'", Ast.Name)
    end

    IrGenerator.Symbols[Ast.Name] = {
      Type = Ast.Type,
      Register = Register,
    }

    if Ast.Value then
      local Value = IrGenerator:GenerateValue(State, Ast.Value)

      IrGenerator.Ir = {
        "mov",
        Register,
        Value,
      }

      IrGenerator:NewIr(State)
    end

    return Register
  elseif Ast.Kind == "VariableAssign" then
    local Value = IrGenerator:GenerateValue(State, Ast.Value)
    local Variable, IsPointer = IrGenerator:FindVariable(State, Ast.Name)
    local VariableRegister = Variable.Register

    IrGenerator.Ir = {
      IsPointer and "str" or "mov",
      VariableRegister,
      Value,
    }
    IrGenerator:NewIr(State)

    return VariableRegister
  elseif Ast.Kind == "Function" then
    return Ast.Value.Name
  elseif Ast.Kind == "Ident" then
    local Variable = IrGenerator:FindVariable(State, Ast)

    if Variable then
      local VariableRegister = Variable.Register

      return VariableRegister
    else
      return Ast.Name
    end
  elseif Ast.Kind == "StringLiteral" then
    local String = Ast.Value .. "\0"
    local ConstantId = IrGenerator:NewConstant(State, String)

    return ConstantId
  elseif Ast.Kind == "BinaryExpression" then
    local Left = IrGenerator:GenerateValue(State, Ast.Left)
    local Right = IrGenerator:GenerateValue(State, Ast.Right)

    local Instructions = {
      ["+"] = "add",
      ["-"] = "sub",
      ["*"] = "mul",
      ["/"] = "div",
      ["%"] = "mod",
      ["&"] = "band",
      ["|"] = "bor",
      ["^"] = "bxor",
      ["<<"] = "shl",
      [">>"] = "shr",
      ["=="] = "eq",
      ["!="] = "neq",
      ["<"] = "lt",
      [">"] = "gt",
      ["<="] = "lte",
      [">="] = "gte",
      ["&&"] = "and",
      ["||"] = "or",
    }

    local Instruction = Instructions[Ast.Operator]
    local ResultRegister = IrGenerator:NewVirtualRegister(State)

    IrGenerator.Ir = {
      "mov",
      ResultRegister,
      Left,
    }
    IrGenerator:NewIr(State)

    IrGenerator.Ir = {
      Instruction,
      ResultRegister,
      Right,
    }
    IrGenerator:NewIr(State)

    return ResultRegister
  elseif Ast.Kind == "UnaryExpression" then
    local Value = IrGenerator:GenerateValue(State, Ast.Value)

    local Instructions = {
      ["-"] = "neg",
      ["!"] = "not",
      ["~"] = "bnot",
    }

    if Ast.Operator == "+" then
      return Value
    end

    local Instruction = Instructions[Ast.Operator]

    if Instruction then
      local ResultRegister = IrGenerator:NewVirtualRegister(State)

      IrGenerator.Ir = {
        "mov",
        ResultRegister,
        Value,
      }
      IrGenerator:NewIr(State)

      IrGenerator.Ir = {
        Instruction,
        ResultRegister,
      }
      IrGenerator:NewIr(State)

      return ResultRegister
    end

    Logger:Error(State, "InternalError", "Unsupported unary operator: %s", Ast.Operator)
  elseif Ast.Kind == "NumberLiteral" then
    return tostring(Ast.Value)
  elseif Ast.Kind == "CharacterLiteral" then
    local Character = string.byte(Ast.Value)

    return tostring(Character)
  elseif Ast.Kind == "IndexExpression" then
    local Object = IrGenerator:FindVariable(State, Ast.Object)
    local Width = IrGenerator:GetElementWidth(State, Object.Type)
    local IndexRegister = IrGenerator:GenerateValue(State, Ast.Index)
    local OffsetRegister = IrGenerator:NewVirtualRegister(State)
    local PointerRegister = IrGenerator:NewVirtualRegister(State)

    IrGenerator.Ir = {
      "mov",
      OffsetRegister,
      IndexRegister,
    }
    IrGenerator:NewIr(State)

    IrGenerator.Ir = {
      "mul",
      OffsetRegister,
      "#" .. Width,
    }
    IrGenerator:NewIr(State)

    IrGenerator.Ir = {
      "mov",
      PointerRegister,
      Object.Register,
    }
    IrGenerator:NewIr(State)

    IrGenerator.Ir = {
      "add",
      PointerRegister,
      OffsetRegister,
    }
    IrGenerator:NewIr(State)

    return PointerRegister, true
  elseif Ast.Kind == "Return" then
    local Value = IrGenerator:GenerateValue(State, Ast.Value)

    IrGenerator.Ir = {
      "ret",
      Value,
    }
    IrGenerator:NewIr(State)
  else
    Logger:Error(State, "InternalError", "Couldn't find a handler for %s", Ast.Kind or "unknown")
  end
end

function IrGenerator:GenerateIr(State, TextIrGenerate)
  for _, Ast in ipairs(State.Ast) do
    IrGenerator:Generate(State, Ast)
  end

  State.Program = {
    Ir = IrGenerator.Program,
    Constants = IrGenerator.Constants,
    Symbols = IrGenerator.Symbols,
  }

  if TextIrGenerate then
    TextIrGenerate({}, State)
  end
end

function TextIrGenerator:NewLine(State, ...)
  State.TextIr = State.TextIr .. string.format(...) .. "\n"
end

function TextIrGenerator:GenerateText(State, Ir)
  local Text = "  "

  if Ir[1] == "Comment" then
    Text = Text .. "// "
    Text = Text .. Ir[2]
  else
    Text = Text .. Ir[1]
    Text = Text .. "("
    Text = Text .. table.concat(Ir, ", ", 2)
    Text = Text .. ")"
    Text = Text .. ";"
  end

  TextIrGenerator:NewLine(State, Text)
end

function TextIrGenerator:GenerateType(State, Type)
  local Text = Type.BaseType

  Type.PointerLevel = Type.PointerLevel + #Type.ArrayDimensions

  local List = {
    unpack(Type.Specifiers),
    unpack(Type.Qualifiers),
    unpack(Type.StorageClasses),
  }

  for _, Name in ipairs(List) do
    Text = Text .. " " .. Name
  end

  Text = Text .. " " .. ("*"):rep(Type.PointerLevel)

  return Text
end

function TextIrGenerator:Generate(State)
  State.TextIr = ""

  for Id, Value in ipairs(State.Program.Constants) do
    local Text = ""

    Text = Text .. "const "
    Text = Text .. 'g_%s = "%s"'
    Text = Text .. ";"

    TextIrGenerator:NewLine(State, Text, Id, StringEscape(Value))
  end

  TextIrGenerator:NewLine(State, "")

  for Name, Variable in pairs(State.Program.Symbols) do
    local Type = TextIrGenerator:GenerateType(State, Variable.Type)
    local Register = Variable.Register
    local Text = ""

    Text = Text .. "extern "
    Text = Text .. "%s = (reg=%s, type=%s)"
    Text = Text .. ";"

    TextIrGenerator:NewLine(State, Text, Name, Register, Type)
  end

  TextIrGenerator:NewLine(State, "")

  TextIrGenerator:NewLine(State, "_start_payload:")

  for _, Ir in ipairs(State.Program.Ir) do
    TextIrGenerator:GenerateText(State, Ir)
  end
end

return {
  Tokenizer = Tokenizer,
  Parser = Parser,
  AstDesugar = AstDesugar,
  IrGenerator = IrGenerator,
  TextIrGenerator = TextIrGenerator,
  CodeGenerator = CodeGenerator,
}
