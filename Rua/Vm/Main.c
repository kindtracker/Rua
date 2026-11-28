#include "Vm.h"

unsigned char Bytecode[] = BYTECODE;

int main(int Argc, char *Argv[]) {
  (void)Argc;
  (void)Argv;

  State Vm = {0};

  Vm.Bytecode = Bytecode;
  Vm.BytecodeSize = sizeof(Bytecode);

  VmLoad(&Vm);
  VmRun(&Vm);
  VmDestroy(&Vm);

  return 0;
}
