

# Local LLM Integration and In-System Development

## 1. Objective

A local LLM can serve as an offline development and maintenance agent for rfOS.

The intended arrangement is:

- The LLM runs locally, without requiring an external service.
- rfOS remains the target operating environment.
- The LLM can inspect the system through an explicit interface.
- The LLM can produce code intended to run inside rfOS or one of its faces.
- TempleOS provides an interactive HolyC development environment.
- rfOS provides the hardware, storage, transport, and runtime facilities.
- The operator retains control over destructive operations and permanent changes.

The goal is not simply to put a chatbot beside the OS. The goal is to let the bot help develop the OS from within its own environment.

## 2. Architecture

The recommended initial architecture is a host-resident model with a local rfOS bridge.

```text
                 LOCAL MACHINE
┌──────────────────────────────────────────────┐
│                                              │
│  Local LLM                                   │
│  Ollama / model runtime                      │
│        │                                     │
│        ▼                                     │
│  Development Agent                           │
│  - source generation                         │
│  - command planning                           │
│  - diagnostics                               │
│  - test evaluation                           │
│        │                                     │
│        ▼                                     │
│  RFOS Bridge                                 │
│  - inspect                                   │
│  - read                                      │
│  - transfer                                  │
│  - execute                                   │
│  - collect results                           │
│        │                                     │
└────────┼─────────────────────────────────────┘
         │ Local connection
         ▼
┌──────────────────────────────────────────────┐
│                    rfOS                      │
│                                              │
│  Runtime / Omega                             │
│        │                                     │
│        ├── Hardware and storage               │
│        ├── Network and transport              │
│        ├── Manifold and faces                 │
│        │                                     │
│        ▼                                     │
│  TempleOS Face                                │
│        │                                     │
│        ├── HolyC source editing                │
│        ├── Interactive compilation             │
│        ├── Live execution                      │
│        └── Guest filesystem                    │
│                                              │
└──────────────────────────────────────────────┘
```

The bridge is a separate component. It must not be confused with an existing rfOS command or assumed to be implemented merely because rfOS has network and tunnel facilities.

## 3. Local model connection

A local model runtime can expose an HTTP interface on the host.

For an Ollama installation using its usual local endpoint:

```text
http://127.0.0.1:11434
```

The agent communicates with the model through that local endpoint. The model does not need internet access.

The bridge then communicates with rfOS through a separate connection.

These are two distinct connections:

1. Agent to model runtime.
2. Agent to rfOS.

Do not expose the model endpoint or the rfOS bridge to an untrusted network merely to make them accessible to each other.

## 4. The bridge: a controlled interface into rfOS

The bridge should expose a small set of operations rather than unrestricted host access.

Recommended initial operations:

| Operation | Function |
|---|---|
| `status` | Read system identity, uptime, and active face. |
| `help` | Retrieve the available runtime and payload commands. |
| `inspect` | Retrieve hardware and subsystem information. |
| `read` | Read permitted source or storage content. |
| `transfer` | Transfer source into a designated guest location. |
| `compile` | Request compilation through the appropriate guest environment. |
| `execute` | Run an explicitly approved program. |
| `capture` | Return screen, console, or execution output. |
| `checkpoint` | Request a supported state-preservation operation. |

These are proposed bridge operations, not existing rfOS command names.

The bridge should initially be read-only except for explicitly authorized source transfers and test operations.

## 5. Building from inside rfOS

The development cycle should use the environment that will ultimately run the program.

### Stage A — Inspect

The agent requests the current system state:

```text
help
info
dna
omega
uptime
ps
tree
```

It then inspects the relevant source or subsystem.

The model must distinguish between:

- Source code.
- Runtime command handlers.
- Payload-provided commands.
- Guest programs.
- Host-side utilities.
- Build-time configuration.

A command mentioned in help is not proof that its implementation exists or works.

### Stage B — Generate source

The agent produces source for the intended target.

Examples:

- HolyC for the TempleOS face.
- NASM for the x86-64 runtime and firmware.
- Appropriate source for rfOS strands and manifold components.
- Host-side code for the bridge and development tooling.

Each generated artifact should identify its intended execution environment and dependencies.

### Stage C — Transfer source

The bridge transfers the source into the correct environment.

Possible transfer mechanisms include:

- An explicitly implemented rfOS file-transfer interface.
- A supported guest disk or shared-storage mechanism.
- A controlled serial or virtual-device transport.
- A host-mediated file import.

Do not assume the TempleOS guest can directly access the host's filesystem.

### Stage D — Compile and run

For TempleOS source, the agent can use the native interactive development model:

```text
Ed("Repair.HC");
```

The operator or authorized agent edits the source, saves it, and invokes compilation through the TempleOS environment.

For a test program:

```c
U0 AgentTest()
{
    "Local agent test successful.\n";
}

AgentTest;
```

The source is compiled and executed in the guest. The bridge collects the resulting output.

The model can then compare the result against the requested behavior and propose another edit.

### Stage E — Verify and preserve

A successful execution is not yet a permanent system modification.

The agent must identify whether the result exists as:

1. A live function in the current TempleOS task.
2. A saved guest source file.
3. A persistent guest filesystem change.
4. A changed rfOS runtime or payload.
5. A rebuilt bootable image.

Only the appropriate persistence operation makes the repair survive the corresponding reset or reboot.

## 6. Autonomy levels

The agent should have progressively broader permissions.

| Level | Capability | Approval |
|---|---|---|
| 0 | Read-only inspection | No per-command approval |
| 1 | Generate source and proposed patches | Operator reviews |
| 2 | Transfer files into a designated workspace | Authorized |
| 3 | Compile and execute tests | Authorized |
| 4 | Modify persistent guest files | Explicit approval |
| 5 | Modify boot-critical source or firmware | Explicit approval |
| 6 | Rebuild or replace bootable images | Explicit approval |

The model should never silently promote its own permission level.

A failed test must not trigger an automatic destructive repair.

## 7. Safety and recovery

The agent should operate under a strict separation of authority.

- The model can recommend commands.
- The bridge can enforce which commands are available.
- rfOS executes only operations exposed by the bridge.
- The operator approves persistent or destructive operations.

The bridge should maintain an append-only operation log containing:

```text
TIMESTAMP:
MODEL:
SYSTEM IDENTITY:
ACTIVE FACE:
REQUESTED OPERATION:
SOURCE FILE:
SOURCE HASH:
EXECUTED COMMAND:
RESULT:
APPROVAL:
PERSISTENCE LEVEL:
```

The bridge should reject:

- Unapproved raw disk writes.
- Unapproved firmware replacement.
- Unapproved boot-sector modifications.
- Arbitrary host shell execution.
- Commands outside its configured allowlist.
- Writes outside the designated development workspace.

A model-generated repair must not overwrite the only known-good copy.

## 8. Offline operation

The model, its weights, the bridge, source files, and build tools should all be stored locally.

The system should be able to continue operating when:

- The internet is unavailable.
- DNS is unavailable.
- External model APIs are unavailable.
- The host is disconnected from external networks.

The LLM should be able to use locally stored source and documentation as its knowledge base.

A particularly useful arrangement is to give the agent indexed copies of:

- The field manual.
- The command reference.
- The architecture document.
- The firmware history.
- The current source tree.
- The known-good build manifest.
- The repair and regression ledger.

The model should be able to answer questions from these sources before attempting a modification.

## 9. The eventual self-development loop

The intended end state is:

```text
INSPECT
   ↓
UNDERSTAND
   ↓
GENERATE
   ↓
TRANSFER
   ↓
COMPILE
   ↓
EXECUTE
   ↓
OBSERVE
   ↓
COMPARE
   ↓
REVISE
   ↓
PRESERVE
```

The important property is that the model is not merely generating code for an external developer to install later.

It is participating in the development cycle of the running system.

TempleOS is particularly valuable here because its interactive compiler makes short edit-and-test cycles possible. rfOS supplies the wider runtime and hardware environment. The host-resident model supplies reasoning and source generation.

## 10. Implementation milestones

1. **Local model:** verify the local model endpoint and offline operation.
2. **Read-only bridge:** retrieve rfOS help, identity, status, and hardware information.
3. **Console bridge:** transmit input and collect output.
4. **Source transfer:** move a small HolyC file into the TempleOS guest.
5. **Live development:** compile, execute, and capture test results.
6. **Persistence:** save the source and verify it survives a guest restart.
7. **Build integration:** allow approved source changes to enter the normal rfOS build process.
8. **Controlled agent:** introduce permissions, operation logging, and approval gates.
9. **Self-development:** let the agent propose and test changes across rfOS components.

The first milestone should be a working round trip:

**Local LLM → rfOS → TempleOS → compile → execute → result returned to LLM.**

That proves the essential architecture before introducing autonomous system modification.

