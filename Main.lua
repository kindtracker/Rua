local Rua = require("Rua.Rua")

local State = Rua.new()
local FileName = nil
local OutputFile = "a.rualc"
local Language = "lua"
local ArgumentIndex = 1

while ArgumentIndex <= #arg do
  local Argument = arg[ArgumentIndex]

  if Argument == "--HiddenDevMode" then
    Rua._DevMode = true
  elseif Argument == "-o" then
    ArgumentIndex = ArgumentIndex + 1
    OutputFile = arg[ArgumentIndex]
  elseif Argument == "-x" then
    ArgumentIndex = ArgumentIndex + 1
    Language = arg[ArgumentIndex]:lower()
  else
    FileName = Argument
  end

  ArgumentIndex = ArgumentIndex + 1
end

if Language == "x" then
  OutputFile = "a.ruac"
end

State.FileName = FileName
State.Language = Language

local Result, Error = Rua:Compile(State)
if not Result then
  return
end

local OutputPtr, OpenError = io.open(OutputFile, "wb")
OutputPtr:write(Result)
OutputPtr:close()
