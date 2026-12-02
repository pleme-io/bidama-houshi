{
  description = "bidama-houshi, a blue distribution";

  inputs.blue.url = "github:pleme-io/blue";

  inputs.engenho = {
    url = "github:pleme-io/engenho";
    flake = false;
  };

  outputs =
    { blue, engenho, ... }:
    blue.lib.project {
      src = ./.;
      checks =
        { gate, ... }:
        {
          kurasuta-kinds-fresh = gate "kurasuta-kinds-fresh" (
            blue.inputs.nixpkgs.lib.optional (
              builtins.readFile "${engenho}/engenho-types/blue/kinds.b"
              != builtins.readFile ./bidamas/houshi/kurasuta/kinds/kinds.b
            ) "bidamas/houshi/kurasuta/kinds/kinds.b is not engenho-kube-codegen's output at the pinned engenho: copy engenho-types/blue/kinds.b from that revision over it"
          );
        };
    };
}
