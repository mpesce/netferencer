# Netference Windows CUDA/RPC runtime

This directory is portable. Copy the whole directory to a Windows NVIDIA PC;
the CUDA toolkit and Visual Studio are not required on the destination.
An NVIDIA display driver compatible with CUDA 12 is required.

The CUDA binary contains native kernels for:

- `sm_52`: GTX 980 Ti
- `sm_75`: RTX 2070 Super
- `sm_86`: RTX 3070 Ti

On each worker PC:

1. Run `diagnose.ps1` and confirm that `CUDA0` is listed.
2. From an elevated PowerShell, run `open-worker-firewall.ps1` once.
3. Run `start-worker.ps1`.
4. Note the PC's wired-Ethernet IPv4 address printed by `diagnose.ps1`.

The RPC protocol has no authentication or encryption. The firewall rule is
limited to Private networks and the local subnet; never port-forward TCP 50052.
