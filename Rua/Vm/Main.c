unsigned char Bytecode[] = BYTECODE;
State Vm = {0};

int main(int Argc, char *Argv[]) {
  Vm.Bytecode = Bytecode;
  Vm.BytecodeSize = sizeof(Bytecode);

  if (Vm.BytecodeSize < 8) {
    Crash("Invalid Rua file");
  }

  if (memcmp(Vm.Bytecode, "\177Rua", 4) != 0) {
    Crash("Invalid Rua file");
  }

  Vm.Pc = 4;

  VmReadUint32(&Vm, &Vm.ConstantCount);

  if (Vm.ConstantCount > SIZE_MAX / sizeof(char *)) {
    Crash("Constant table is too large");
  }

  Vm.Constants = calloc(Vm.ConstantCount, sizeof(char *));

  if (Vm.Constants == NULL && Vm.ConstantCount != 0) {
    Crash("Failed to allocate constant table");
  }

  for (uint32_t Idx = 0; Idx < Vm.ConstantCount; Idx++) {
    uint32_t Length;
    VmReadUint32(&Vm, &Length);

    if (Length > Vm.BytecodeSize - Vm.Pc) {
      Crash("Constant %u exceeds bytecode bounds", Idx);
    }

    Vm.Constants[Idx] = malloc((size_t)Length + 1);

    if (Vm.Constants[Idx] == NULL) {
      Crash("Failed to allocate constant %u", Idx);
    }

    memcpy(Vm.Constants[Idx], &Vm.Bytecode[Vm.Pc], Length);
    Vm.Constants[Idx][Length] = '\0';

    Vm.Pc += Length;
  }

  if (VmRun(&Vm) == RuaFail) {
    return 1;
  }

  return 0;
}
