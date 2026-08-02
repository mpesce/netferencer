# Netferencer

Run one GGUF language model across NVIDIA GPUs in multiple Windows PCs using the
`llama.cpp` RPC backend and an ordinary private Ethernet LAN.

Netferencer builds a portable CUDA/RPC runtime, prepares worker PCs, verifies
connectivity, benchmarks local versus distributed inference, and launches an
OpenAI-compatible coordinator server.

> [!WARNING]
> The `llama.cpp` RPC protocol has no authentication or encryption. Use it only
> on a trusted private network. Never expose TCP 50052 to the internet.

## Proven configuration

The initial system was tested over switched gigabit Ethernet with:

- Coordinator: RTX 2070 Super, 8 GB (`sm_75`)
- Worker: RTX 3070 Ti Laptop GPU, 8 GB (`sm_86`)
- Worker: GTX 980 Ti, 6 GB (`sm_52`)
- Aggregate VRAM: 22 GB
- Model: Qwen3-Coder-30B-A3B-Instruct Q4_K_M GGUF, approximately 18.6 GB
- Context: 65,536 tokens using Q4 KV cache and Flash Attention
- Sustained generation: approximately 20 tokens/second

At a 4K context with the default F16 KV cache, the same setup generated about
30 tokens/second. Results depend on model, prompt, GPU clocks, display usage,
and network conditions.

## What is included

- Reproducible Windows CUDA/RPC build pinned to a known `llama.cpp` revision
- Portable worker runtime assembly
- Worker diagnostics, local tensor cache, and firewall helper
- Multi-worker TCP health check
- Local and distributed benchmark wrapper
- OpenAI-compatible coordinator launcher
- Configurable context, KV-cache types, Flash Attention, parallel slots, bind
  address, and port

Model files, compiled binaries, CUDA redistributables, build output, and the
vendored `llama.cpp` checkout are deliberately excluded from Git.

## Requirements

### Build machine

- Windows 10 or 11
- Git
- CMake
- Visual Studio 2022 C++ build tools
- NVIDIA CUDA Toolkit 12.x
- Enough disk space for a multi-architecture CUDA build

### Worker machines

- Windows 10 or 11
- A compatible NVIDIA display driver
- Wired Ethernet strongly recommended

The destination workers do not need Visual Studio or the CUDA Toolkit because
the assembled runtime includes the required CUDA and MSVC runtime DLLs.

## Build

```powershell
git clone https://github.com/mpesce/netferencer.git
cd netferencer
.\scripts\build-windows.ps1 -Fresh
```

The build script clones the pinned `llama.cpp` revision automatically. Native
CUDA kernels are built for `sm_52`, `sm_75`, and `sm_86` by default; override
`-CudaArchitectures` for different GPUs.

The portable runtime is written to:

```text
dist\netference-win-x64-cuda12
```

## Prepare each worker

Copy the entire runtime directory to every worker PC. In that copied directory:

```powershell
.\diagnose.ps1
```

Confirm that `CUDA0` names the expected GPU. Then, once from an Administrator
PowerShell:

```powershell
.\open-worker-firewall.ps1
```

Start the worker:

```powershell
.\start-worker.ps1
```

The worker listens on TCP 50052. Local tensor caching is enabled by default so
unchanged model tensors do not need to be retransmitted after every restart.
Use `-NoCache` only when troubleshooting.

## Test worker connectivity

PowerShell array values must be comma-separated:

```powershell
.\scripts\test-workers.ps1 `
  -RpcServers 192.168.1.31:50052,192.168.1.32:50052
```

## Benchmark

Coordinator GPU only:

```powershell
.\scripts\benchmark.ps1 -ModelPath D:\models\model.gguf
```

Coordinator plus RPC workers:

```powershell
.\scripts\benchmark.ps1 `
  -ModelPath D:\models\model.gguf `
  -RpcServers 192.168.1.31:50052,192.168.1.32:50052
```

Distributed inference is primarily useful for models or KV caches that do not
fit on one GPU. More machines increase capacity; they do not guarantee lower
single-request latency.

## Start the server

Conservative 4K/F16 configuration:

```powershell
.\scripts\start-coordinator.ps1 `
  -ModelPath D:\models\model.gguf `
  -RpcServers 192.168.1.31:50052,192.168.1.32:50052 `
  -ContextSize 4096
```

Tested 64K/Q4-KV configuration:

```powershell
.\scripts\start-coordinator.ps1 `
  -ModelPath D:\models\Qwen3-Coder-30B-A3B-Instruct-Q4_K_M.gguf `
  -RpcServers 192.168.1.31:50052,192.168.1.32:50052 `
  -ContextSize 65536 `
  -CacheTypeK q4_0 `
  -CacheTypeV q4_0 `
  -FlashAttention on `
  -Parallel 1
```

Open <http://127.0.0.1:8080>. The OpenAI-compatible API base is:

```text
http://127.0.0.1:8080/v1
```

The server binds to loopback by default. Do not bind it to a shared network
without adding appropriate authentication and firewall controls.

## Scaling notes

Layer splitting distributes model weights and the KV cache according to free
memory on local and RPC devices. Gigabit Ethernet is sufficient for useful
results because weights remain resident after loading, but every additional
RPC boundary adds latency. Use only as many PCs as required for the model and
context to fit.

The pinned build inherits `llama.cpp`'s current 16-backend scheduler limit. The
CPU consumes one backend, leaving room for at most 15 GPU backends without a
custom rebuild.

## Upstream

Netferencer is orchestration and packaging around
[`ggml-org/llama.cpp`](https://github.com/ggml-org/llama.cpp). See
`PINNED_LLAMA_COMMIT` for the exact tested upstream revision.
