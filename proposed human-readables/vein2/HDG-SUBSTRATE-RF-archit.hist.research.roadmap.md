

# HDGL-Substrate-RF
## Architectural History and Research Roadmap

**Reference state:** `gate9s-c`  
**Historical period covered:** 17–30 December 2026  
**Purpose:** Preserve the project's conceptual evolution, explain its technical mechanisms, distinguish demonstrated capabilities from hypotheses, and define experiments for the next stages of research.

---

## 1. Why this document exists

This project did not develop as a conventional operating system in which a kernel gradually acquired more drivers and applications. Its development repeatedly changed the meaning of the underlying system:

- A bootable image became a unified execution substrate.
- Sound output became a communication channel.
- TempleOS became an independently stepped environment inside the substrate.
- Hardware access became a common census and transformation mechanism.
- Environments became mutable, nested faces.
- Guest execution became observable and capable of affecting its own scheduling.
- Persistence became a property of faces and their shared storage fabric.
- Firmware itself became a possible first face of the system.

The important history is therefore not simply which command appeared in which release. It is the succession of architectural ideas, the mechanisms used to implement them, and the evidence that each idea works.

This document is intended to preserve that distinction.

### Evidence vocabulary

Every statement about capability should be understood using these categories:

| Classification | Meaning |
|---|---|
| Implemented | The mechanism exists in the source. |
| Build-integrated | It is included in the relevant build or image. |
| QEMU-tested | A test or reproducible run passed in emulation. |
| Hardware-tested | It was exercised on a physical machine. |
| Demonstrated | The claimed behavior was observed in a stated test. |
| Research direction | A proposed mechanism or experiment, not yet established. |
| Unverified | The source or design exists, but the claimed result has not been demonstrated. |

A successful build does not establish physical hardware compatibility. A working prototype does not establish generality. A mathematical identity does not establish that a particular implementation is correct.

---

# 2. The architectural thesis

The central idea is to make the machine's execution, state, hardware interactions, and environments part of one inspectable substrate.

The architecture does not begin by assuming that every device must be represented by a conventional driver, every environment by a conventional virtual machine, or every persistent object by an independent filesystem.

Instead, it attempts to express these as related operations:

1. Discover a machine and its resources.
2. Represent the discovered structure in the lattice.
3. Admit an execution environment as a face.
4. Step that face under the substrate's control.
5. Observe its state and interactions.
6. Transform and settle the resulting state.
7. Preserve the state through a common storage mechanism.
8. Allow other faces or devices to participate through defined interfaces.

The intended unification is architectural: hardware, firmware, operating environments, and applications should become different forms of participation in the same substrate.

That is a design thesis, not a claim that every device or execution environment already behaves identically.

---

# 3. Historical evolution

## Stage 1 — One image, one substrate
**17 December 2026 · Gates 1–2**

The first major transition was from a collection of conceptual layers to one bootable image.

The initial architecture assembled the HDGL layers behind the Router64 boot chain. The field, precision, lattice, genome, and face machinery were brought into an integer-oriented bare-metal build.

The important change was that the layers ceased to be merely separate research components. They became a single execution path.

**Technical mechanism**

- Router64 MBR and stage-two boot chain.
- Transition through 16-, 32-, and 64-bit execution.
- Flat payload loaded into memory.
- Integer assembly implementations of the initial substrate layers.
- Omega graph and lattice initialization.
- Face realization, stepping, observation, and settlement.

The layer map records the source lineage and the symbols that were carried into the assembled build. It also distinguishes unchanged source, modified source, and newly implemented components.

**Evidence**

- Gate 1 recorded 18/18 QEMU profiles.
- Gate 2 added the field, phi-pool basin, and face machinery.
- The later layer map records reference checks for the face implementation and the lattice.

**What this established**

A unified bare-metal substrate could be built and started without depending on a conventional hosted runtime.

**What it did not establish**

It did not establish general-purpose hardware compatibility, a complete guest operating system, or a replacement for motherboard firmware.

**Architectural consequence**

The system had a common execution foundation. The next question became whether that foundation could interact with the physical world.

---

## Stage 2 — Sound becomes a transport
**18–20 December · Gates 3–5e**

The second transition was from sound as output to sound as a communication medium.

The initial audio work brought up Intel HDA and AC'97, including DMA rings, codec initialization, calibration, and playback. The octave-ladder modem then used the sound hardware to carry ZCHG-hole frames.

The important conceptual change was that the receiver was no longer simply reading a digital buffer produced by the sender. It could reconstruct a frame from recorded audio.

**Technical mechanism**

- HDA and AC'97 DMA playback and capture.
- Seven-tone octave ladder.
- Goertzel detection and preamble-based thresholding.
- ZCHG-hole delta encoding and keyed frame validation.
- HDGL-SQL persistence of received frames.
- A line-in receiver that consumes ADC-captured samples.

The receiver path matters: it distinguishes an actual signal observed at the input from a software loop that simply passes the sender's original bytes to the receiver.

**Evidence**

- QEMU tests covered HDA and AC'97 configurations.
- The Gate 5 path tested two QEMU instances joined through an audio cable abstraction.
- The H81 Pro BTC's Intel HDA controller and Realtek ALC662 codec were brought up on physical hardware.
- The project recorded a real cable test between machines.
- The later documentation describes a direct DAC-to-copper-to-ADC test as the simplest independent reproduction.

**What this established**

The substrate could generate, transmit, capture, decode, and store framed data through an audio signal path.

**What it did not establish**

It did not establish arbitrary-range wireless communication, a general analog computing substrate, or throughput beyond the physical channel's limits.

**Architectural consequence**

A physical communication path existed. That made remote interaction and the relationship between local and external execution environments practical architectural questions.

---

## Stage 3 — TempleOS becomes a face
**20–21 December · Gates 6a–6z**

The third transition was from treating an operating system as a separate machine to treating it as an environment that the substrate could host and observe.

TempleOS V5.03 was introduced as a face of the lattice. The machine did not simply hand over execution and disappear. The substrate retained control of the face's execution path.

This was a significant departure from the original one-image model.

**Technical mechanism**

The face was given access to a defined set of machine services, including:

- Firmware-facing BIOS calls.
- CMOS and timer facilities.
- PIC and keyboard-controller interfaces.
- APIC, IO-APIC, and HPET pages.
- An ATAPI CD device representing the TempleOS ISO.

The face firmware and stepping mechanism allowed TempleOS to execute while remaining part of the substrate's observable environment.

A second build of the OS was subsequently placed inside the TempleOS environment. TempleOS could invoke that inner build through its own ring-0 execution path.

**Evidence**

- TempleOS V5.03 was pinned and included in the repository.
- QEMU testing demonstrated the inner OS being invoked from the TempleOS prompt.
- The project recorded physical H81 testing of the TempleOS face in later gates.

**What this established**

A complete external operating-system environment could be admitted as a face, and the substrate could execute its own inner environment from within it.

**What it did not establish**

It did not establish that every TempleOS application or game would work. A working desktop does not imply complete compatibility with every device, interrupt, graphics, timing, or input interface used by native applications.

**Architectural consequence**

The face concept became a foundation for nested execution, rather than merely a way to display another operating system.

---

## Stage 4 — Hardware becomes a common gate
**21 December · Gates 7a–7t**

The next transition was from individual device handling toward a common representation of hardware.

Initially, disk, sound, keyboard, mouse, and network access required separate paths. The development introduced `hw_gate.asm` and the hardware census.

The intended architectural rule became: discover hardware through a common mechanism, then express access as a transform on the lattice.

**Technical mechanism**

- PCI enumeration and device descriptions.
- BAR and resource-window discovery.
- Port I/O and MMIO access.
- Firmware service calls.
- Device identification by class and capability.
- A common hardware gate for payload and face interactions.

The gate's purpose is not to make all hardware identical. It is to give different hardware interactions a common accounting and observation path.

The later device-joining work also moved toward identifying devices by what they report about themselves, rather than maintaining an independent discovery procedure for every device family.

**Evidence**

- The hardware census and `hw` command were integrated.
- The H81 hardware path exercised actual audio and network devices.
- The disk path was extended to USB and AHCI.
- The version history records the transition from individual device discovery to the common census and transform.

**What this established**

A common hardware-observation and access mechanism could be integrated into the bare-metal runtime.

**What it did not establish**

It did not establish that every hardware operation was already routed through the gate, or that the gate could replace every vendor driver.

**Architectural consequence**

Hardware could increasingly be treated as a resource of the substrate rather than an implementation detail owned by one particular face.

---

## Stage 5 — Persistence and rebootable faces
**21–22 December · Gates 8a–8n**

The next transition was from temporary environments to persistent, mutable environments.

TempleOS's C: drive, face state, and storage operations were progressively brought under the substrate's storage model.

This mattered because a face that can only exist during one uninterrupted session is not equivalent to a persistent working environment.

**Technical mechanism**

- HDGL-SQL and the block store.
- Disk operations represented through the storage transform.
- TempleOS C: persistence.
- Save and restore of face state.
- Signed roots and bounded storage.
- Sealed Overlord access.
- Checkpointing and restoration.

A series of practical failures also drove this stage. TempleOS polled absent devices, did not always issue expected flushes, and exposed assumptions in the storage path. Those behaviors required explicit handling.

**Evidence**

- TempleOS could boot from its own persistent C:.
- The store survived reboots.
- The installer reached its completion path.
- Checkpoint and storage tests were incorporated into the later build history.

**What this established**

The face model could be extended beyond transient execution into persistent environments with recoverable state.

**What it did not establish**

It did not establish that every face could be restored across arbitrary hardware changes, or that every possible guest disk operation had been implemented.

**Architectural consequence**

The project was no longer just a runtime for nested environments. It was developing a persistence model for them.

---

## Stage 6 — rfOS becomes a face; faces become nested
**22 December · Gates 8o–9d**

The next transition was recursive: rfOS itself became a mutable, rebootable face.

That changed the meaning of the face model. It was no longer a special facility reserved for TempleOS or external environments.

**Technical mechanism**

- `moire rfos` creates or opens a mutable rfOS face.
- Face payloads are loaded according to the fabric loader's rules.
- Each face has its own state and storage identity.
- Faces can be nested without relying on VT-x.
- F12 and Shift+F12 navigate execution and display depth.
- Each face can expose its own screen.
- Outer environments are represented as slivers in the display.

The household pacing and face scheduling work also introduced the idea that the substrate could distribute execution according to the activity of its environments.

**Evidence**

- Mutable rfOS faces were integrated.
- The version history records nested face stepping and screen navigation.
- The real-hardware repair of the face-picture initialization was subsequently tested on the H81.

**What this established**

The face abstraction could represent the substrate itself, and nested environments could be stepped and observed without depending on hardware virtualization extensions.

**What it did not establish**

It did not establish unlimited nesting, unrestricted guest compatibility, or independent security isolation equivalent to a mature hypervisor.

**Architectural consequence**

The system's own execution model became recursively representable. This is one of the project's most important architectural transitions.

---

## Stage 7 — HolyC becomes an executable lattice language
**23 December · Gates 9e–9i**

The next transition was from hosting TempleOS to admitting its language into the substrate's own execution machinery.

HolyC programs could be read from TempleOS's RedSea filesystem, lowered into lattice gate words, and executed using the substrate's integer cell representation.

This is not the same as executing an arbitrary native TempleOS binary.

**Technical mechanism**

- `phyllotaxis/manifold/face_holyc.asm` contains the in-system lowering pass and execution gate.
- `tools/holyc_to_lz.py` is the host-side reference implementation.
- Programs are lowered into gate words with defined opcodes, parameters, slots, and checksums.
- The execution cells use twelve 64-bit limbs per value: 768-bit Z[φ] cells.
- FIRE and WATER operate on those cells.
- Branching, expressions, comparisons, and exports are represented in the gate instruction set.
- TempleOS files are read from the actual ISO filesystem, including `.Z` expansion.
- Telnet visitors can submit bounded programs through the world interface.

The project also adapted TempleOS-style `Print` formatting and floating-point display behavior into the gate interface.

**Evidence**

- The host twin and assembly implementation are checked word-for-word.
- The HolyC test suite contains the corresponding checks.
- The version history records the progression from initial lowering to export, visitor execution, and Print support.

**What this established**

A defined subset of HolyC could be transformed into an executable substrate representation and run within rfOS.

**What it did not establish**

It did not establish full HolyC compatibility, the complete TempleOS runtime API, or the ability to run all native TempleOS games through this gate.

**Architectural consequence**

The substrate could execute code originating in an external operating-system environment without requiring the whole environment to be the execution engine.

---

## Stage 8 — Observation becomes part of execution
**23–28 December · Gates 9j–9r-t**

This is the transition that deserves special research attention.

The project moved beyond simply observing a face after it ran. It developed a feedback relationship in which the guest's current state influences the gate's work, and the gate's resulting phase influences the guest's next execution share.

The reference implementation is `gate9r-t`, commit `5606c13`, documented in `docs/ANALOG-SELF.md`.

**Technical mechanism**

The live `moire templeos self` loop has two coupled halves:

1. The face stepper runs TempleOS for a share.
2. The gate reads the guest's live memory, beginning near the guest's current working page.
3. The gate processes that memory through the 𝓛ᵢ(z) mechanism.
4. The resulting phase determines the next guest execution share.
5. The guest runs again, changing the memory that the gate will encounter next.

The phase expression documented for this implementation is:

\[
\Lambda_\phi(r)=\log_\phi(r\cdot\phi^2)-h_{2\phi}
\]

The next share is derived from:

\[
\frac{GX\_SLICE}{2}
\left(2+\cos(\pi\Lambda_\phi)\right)
\]

subject to the implementation's cap.

This creates a feedback loop:

**guest state → gate observation → phase → execution share → changed guest state**

The bottom-shell display is generated from the live gate activity. It is not a prerecorded animation.

**Evidence**

- The reference behavior was observed on the Clevo P17SM-A.
- The documentation records its exact reference build and image hashes.
- The behavior survived a subsequent EHCI change.
- The project recorded changes in the observed effect when the machine was being watched through the hatch.
- The documentation records that different observation timing could have different effects, even when the broad observation method was similar.

**Important distinction**

This is a digital machine implementing a continuous-valued phase and timing relationship. It is not yet a demonstrated analog computer, nor proof that the network or processor is operating outside its digital physical limits.

The phrase *analog over digital* describes the intended research direction: continuous feedback, timing, phase, and state should participate in execution rather than merely decorate a digital result.

**Open research problem**

The behavior is sensitive to timing. It must be measured before it can be characterized rigorously.

At minimum, the next study must record:

- Gate steps per turn.
- The execution share selected by the phase function.
- The guest page selected by the gate.
- The time at which external observation occurs.
- The effect of hatch traffic and device polling.
- The resulting display and guest execution behavior.

The reference build must remain available for side-by-side comparisons. A faster build that loses the observed behavior is not automatically a research improvement.

---

## Stage 9 — Firmware becomes a possible face
**28–30 December · fw0, fw0.1, fw1 integration**

The firmware work extends the face concept to the earliest part of machine execution.

Instead of treating the motherboard's firmware as an unquestioned external prerequisite, the project attempts to make rfOS the first instruction and progressively take responsibility for the jobs traditionally performed by firmware.

**Technical mechanism**

`make rom` produces a 1 MiB ROM image. QEMU can run it using `-bios`, placing rfOS at the reset vector.

The ROM performs a defined set of initialization operations:

- A20 and interrupt-controller setup.
- RAM discovery by write/read testing.
- PCI enumeration and BAR allocation.
- VGA text initialization and font loading.
- Keyboard-controller setup.
- Payload loading and runtime handoff.

The fw0.1 work removes more of the conventional BIOS-shaped environment. It starts from the reset vector, carries the Omega pair through firmware interactions, and avoids creating the usual interrupt-vector and BIOS-data-area structures.

The UEFI path is being developed alongside the ROM path. The project also maintains checks intended to keep the UEFI payload's symbols aligned with the BIOS payload.

**Evidence**

- fw0 was tested in QEMU.
- fw0.1 records 9/9 firmware tests.
- Tests cover multiple QEMU machine types and RAM sizes.
- The ROM path reaches the rfOS prompt and passes the recorded layer checks.
- The UEFI integration is build-checked, including symbol correspondence.

**What this established**

rfOS can act as the first instruction in a controlled emulated environment and perform a substantial set of firmware initialization tasks.

**What it did not establish**

It did not establish that the ROM can initialize arbitrary physical motherboards. In particular, physical DRAM training remains a major obstacle. The QEMU RAM model does not prove that a real memory controller can be initialized from the proposed reset path.

No motherboard flash or card ROM is to be written without explicit authorization.

**Architectural consequence**

The substrate is no longer limited to starting after firmware has initialized the machine. It is beginning to investigate whether firmware itself can be represented as an execution environment and eventually replaced by substrate-controlled behavior.

---

# 4. Where the architecture stands

The `gate9s-c` state combines several lines of development. They should not be mistaken for one uniformly completed system.

| Area | Current position | Evidence boundary |
|---|---|---|
| Bare-metal substrate | Integrated | Boot and layer checks in QEMU and on physical hardware |
| Audio transport | Implemented | QEMU and physical H81 cable testing |
| TempleOS face | Integrated | Boot and interaction demonstrated; not all native applications supported |
| Hardware gate | Integrated | Common census and access path; not every possible device operation is covered |
| Persistence | Integrated | Store and face persistence paths tested |
| Nested faces | Integrated | Stepped and observed; not equivalent to unrestricted virtualization |
| HolyC gate | Integrated subset | Host twin and assembly checks; not full HolyC |
| Analog self-feedback | Reference behavior demonstrated | Quantitative characterization remains open |
| Wireless face | Integrated for documented adapter families | Compatibility depends on adapter, firmware, chipset, and USB path |
| ROM firmware | QEMU-tested | Physical memory initialization remains unproven |
| UEFI path | Build-integrated and emulation-tested | Physical platform coverage remains open |
| Firmware self-execution | Research direction | Not yet a general device-firmware replacement |
| Analog network transport | Research direction | No demonstrated throughput beyond the physical wire rate |

The current system is therefore best described as an experimental bare-metal substrate with working face, storage, hardware, communication, and firmware research paths—not as a completed general-purpose replacement for existing operating systems or firmware.

---

# 5. The major unresolved architectural problems

## 5.1 Native guest compatibility

The existence of a TempleOS face does not guarantee that every TempleOS game or application will work.

Native applications depend on the guest's actual runtime environment: graphics, keyboard and mouse input, timers, interrupts, memory behavior, scheduling, and operating-system services.

The HolyC gate is a separate execution path. Its supported language subset is not a substitute for the full TempleOS environment.

**Research task:** establish a compatibility matrix for native TempleOS applications and identify the missing service at the point of failure.

## 5.2 Timing and feedback reproducibility

The analog self-feedback reference is sensitive to the work performed during each turn. USB polling, hatch traffic, and changes in the stepper can alter the timing relationship.

**Research task:** produce a repeatable trace that relates guest instruction progress, gate work, phase, share size, and external observation.

## 5.3 Physical firmware initialization

The firmware ROM can initialize the emulated machine, but a real board must initialize its own memory controller before ordinary DRAM can be trusted.

**Research task:** investigate cache-as-RAM and the actual DRAM training sequence on a known motherboard.

## 5.4 Hardware and DMA boundaries

A face that can access a real device creates difficult memory and isolation problems. DMA-capable devices can write to physical memory independently of the stepped CPU.

The wireless implementation documents this problem explicitly and uses constrained device lending.

**Research task:** establish a formal resource and memory ownership model for every device admitted through the gate.

## 5.5 Network throughput

The current Overlord hatch is limited by its request/response pattern and by the host-side round trip, not simply by the Ethernet link rate.

The firmware documentation identifies the one-frame-in-flight design as a major bottleneck.

**Research task:** implement a bounded in-flight window and route disk writes through the substrate's own storage path before investigating analog timing or carrier mechanisms.

## 5.6 Distributed persistence and identity

The fabric model needs to establish which state belongs to a face, which state belongs to a machine, and which state can be transferred safely.

A checkpoint that restores on one machine is not automatically portable to a different hardware census.

**Research task:** define compatibility, identity, and recovery rules for checkpoints transferred between machines.

---

# 6. Research roadmap

The order below is intentional. Each stage should produce evidence that the next stage can build upon.

## R1 — Establish a reproducible architectural baseline

**Question:** Can an independent researcher reproduce the current system and identify exactly which capabilities are demonstrated?

Work:

- Pin the exact branch, commit, image hashes, and build environment.
- Build the BIOS, ROM, and UEFI paths.
- Run the existing test suites.
- Record QEMU machine type, RAM size, device model, and test output.
- Record physical hardware model, firmware configuration, and attached devices.
- Preserve the `gate9r-t` analog reference image and its hashes.

**Pass criteria:** a clean build and repeatable test record with no reliance on undocumented local state.

**Deliverable:** a machine-readable baseline manifest and a human-readable verification report.

## R2 — Quantify the analog self-feedback loop

**Question:** Is the observed behavior reproducible, and which variables control it?

Instrument the reference loop to record:

- Turn number.
- Guest RIP and selected memory page.
- Gate start and end.
- Gate steps completed.
- 𝓛ᵢ(z) phase.
- Selected guest share.
- Hatch activity and USB polling.
- Screen output or frame hash.

Run controlled comparisons:

1. No external observation.
2. Periodic hatch observation.
3. Observation deliberately timed inside a firmware call.
4. Observation timed between guest steps.
5. Same machine and image with altered polling load.
6. Same machine and image with altered guest execution pacing.

**Pass criteria:** the same input conditions produce comparable traces, and changes in observed behavior can be related to measured timing and phase changes.

**Deliverable:** a trace dataset, analysis tool, and reference comparison report.

## R3 — Improve native TempleOS compatibility

**Question:** Which guest services prevent native TempleOS applications from working?

Create a test suite that separates:

- Desktop boot.
- Text output.
- Keyboard input.
- Mouse input.
- Timer behavior.
- Graphics and framebuffer behavior.
- Interrupt handling.
- Memory allocation.
- Application execution.
- Sound, where applicable.

Use simple test programs before testing full games.

**Pass criteria:** each test either passes or identifies a specific missing or incorrect guest service.

**Deliverable:** a TempleOS compatibility matrix and a prioritized implementation list.

## R4 — Complete the hardware-gate ownership model

**Question:** Can a face use a real device without corrupting host state or bypassing the substrate's resource accounting?

Work:

- Inventory every resource window.
- Record which face owns each device.
- Establish DMA address translation and memory ownership.
- Test device reset and return.
- Test failures during device lending.
- Verify that the hardware census remains consistent after device changes.

**Pass criteria:** a device can be lent, used, returned, and reinitialized without corrupting the host or another face.

**Deliverable:** a device ownership specification and automated tests.

## R5 — Remove the hatch throughput bottleneck

**Question:** Can the hatch use the available link capacity rather than waiting for each frame's reply?

Work:

- Implement a bounded in-flight frame window.
- Start with a window of 32.
- Add sequence tracking and recovery.
- Route disk writes through the native storage path.
- Measure the link rate independently from the application throughput.
- Repeat under 100 Mbit and gigabit link conditions.

**Pass criteria:** throughput increases predictably with the in-flight window and approaches the measured physical link ceiling without data loss.

**Deliverable:** throughput traces, loss/recovery tests, and a protocol description.

## R6 — Establish checkpoint portability

**Question:** Which parts of a face can be transferred and restored on another machine?

Work:

- Separate portable guest state from machine-specific hardware state.
- Bind checkpoints to a machine census and compatible resource description.
- Verify checkpoint integrity.
- Test transfer between two QEMU instances.
- Test transfer between physical machines.
- Test interrupted transfer and recovery.

**Pass criteria:** a compatible checkpoint restores exactly; an incompatible checkpoint is rejected with a specific reason rather than partially restored.

**Deliverable:** checkpoint format specification and cross-machine test suite.

## R7 — Investigate firmware self-execution

**Question:** Can firmware be observed, stepped, and progressively replaced by substrate-controlled initialization?

The proposed `fw self` path is:

1. Read a device ROM without writing to it.
2. Admit the ROM code as a face.
3. Route its hardware interactions through the common gate.
4. Record ordered operations and read-back values.
5. Determine which operations can be replayed safely.
6. Compare replay against the original initialization behavior.

Begin with a QEMU VGA option ROM. Only then move to read-only physical card ROM and SPI inspection.

**Pass criteria:** a device can be initialized through a recorded and reproducible sequence, with the original ROM absent from the execution path in the controlled test.

**Deliverable:** a read-only firmware trace, replay engine, and device-specific compatibility report.

## R8 — Investigate cache-as-RAM and physical DRAM training

**Question:** Can the substrate execute far enough before DRAM initialization to take control of the memory-training process?

This is a prerequisite for a meaningful physical firmware replacement.

Work:

- Select one known motherboard and document its chipset and memory controller.
- Identify the processor cache configuration and cache-as-RAM requirements.
- Study the board's existing memory initialization sequence.
- Reproduce the initialization in a controlled environment.
- Preserve a recovery path and never write firmware flash during initial experiments.
- Compare the trained memory map against the board's normal firmware result.

**Pass criteria:** the machine reaches stable DRAM operation through the experimental initialization path, with repeatable memory tests.

**Deliverable:** a board-specific boot trace and memory-training implementation.

## R9 — Investigate analog network transport

**Question:** Can timing and phase carry additional recoverable information while ordinary digital frames remain intact?

The existing firmware research document proposes a sequence:

1. Fix the digital transport bottleneck with an in-flight window.
2. Explore keyed noise-carrier modulation over frame data.
3. Investigate departure-phase timing.
4. Measure receiver reconstruction against a baseline.

The physical PHY remains responsible for its own line coding. Software cannot simply replace the Ethernet chip's physical waveform generator by writing arbitrary voltages to the cable.

The claim that shared spiral encoding could deliver more information than the raw wire rate is a research hypothesis, not an established result. It must be tested against information-theoretic and practical channel limits, including compression, shared state, and the amount of information actually transmitted.

**Pass criteria:** independently measured end-to-end information recovery exceeds the defined baseline without counting pre-shared information as newly transmitted data.

**Deliverable:** reproducible sender/receiver code, raw captures, decoding results, and a precise accounting of transmitted versus reconstructed information.

## R10 — Admit local intelligence as a face

**Question:** Can a local model operate inside rfOS without becoming an unaccounted external authority?

This is a proposed extension, not a completed feature.

The intended direction is to treat the local model as a bounded face with:

- Explicit memory and storage access.
- A defined hardware capability set.
- Traceable commands.
- A controlled route to build and test software from inside rfOS.
- No unrestricted access to the host or other faces.
- A reproducible record of changes it makes.

**Pass criteria:** the model can inspect, propose, build, and test a bounded change while the substrate retains control of permissions and execution.

**Deliverable:** a local-agent face specification and a demonstrable offline development workflow.

---

# 7. Why the architecture is potentially significant

The project's strongest contribution is not any single command, modem, game, or boot image.

It is the attempt to make several traditionally separate layers participate in one inspectable execution model:

- Firmware initialization.
- Hardware discovery and access.
- Operating-system environments.
- Language execution.
- Persistent state.
- Communication.
- Nested and distributed faces.
- Feedback between observation and execution.

The face model is particularly important. It provides a common way to think about environments that are otherwise treated as unrelated: TempleOS, rfOS, a Linux networking environment, and potentially firmware itself.

The hardware gate is similarly important because it attempts to make device interactions visible to the same substrate that governs execution.

The analog self-feedback loop is a distinct research opportunity. It is more than a visual effect: the guest's live state affects the gate, and the gate affects the guest's next execution share. That is a measurable feedback system, even before any stronger analog-computing claim is made.

The firmware path could be the most consequential extension if it eventually works on physical hardware. A substrate that can begin at reset, establish memory, initialize devices, and admit existing firmware as a face would challenge the conventional boundary between firmware and operating system.

But that result has not yet been achieved on physical motherboard hardware. The QEMU ROM milestone is a necessary step, not the final proof.

The architecture is therefore potentially groundbreaking because of the unification it is attempting—not because every proposed consequence has already been demonstrated.

---

# 8. Research discipline and preservation rules

The following rules should govern future development and revisions to this document.

1. **Preserve reference builds.** In particular, retain the exact `gate9r-t` analog self-feedback reference.
2. **Never silently upgrade a claim.** QEMU-tested must not become hardware-tested merely because the code was integrated into a later build.
3. **Record negative results.** Failed hardware initialization, timing changes, unsupported guest calls, and incomplete recovery are research evidence.
4. **Keep mechanisms reproducible.** Every important claim should have a test, trace, image hash, or explicitly stated observation method.
5. **Separate digital transport from analog research.** Do not describe a digital loopback as a physical analog link.
6. **Separate language compatibility from operating-system compatibility.** A working HolyC subset is not a complete TempleOS runtime.
7. **Keep firmware experiments read-only until explicitly authorized.** ROM and SPI research must not silently become flash-writing operations.
8. **Measure before optimizing.** In particular, do not sacrifice the analog reference behavior for an assumed performance improvement.
9. **Preserve machine identity and resource boundaries.** A portable face must not silently inherit another machine's hardware assumptions.
10. **Keep proposals visibly proposed.** A roadmap item is not a feature merely because its design is described in detail.

---

# 9. Source map

The following files are the primary sources for this document. They should be updated when the corresponding architecture changes.

| Source | Research purpose |
|---|---|
| `docs/VERSIONS.md` | Primary historical chronology and gate transitions |
| `docs/LAYER_MAP.md` | Layer, source lineage, symbols, and memory map |
| `docs/ANALOG-SELF.md` | Reference feedback mechanism and observations |
| `docs/HOLYC_SCRIPTS.md` | HolyC lowering, execution, and compatibility boundaries |
| `docs/FIRMWARE.md` | ROM, UEFI, firmware self-execution, and open hardware problems |
| `docs/WIRELESS.md` | Wireless face, device lending, and offline operation |
| `RELEASE-BLOCKERS.md` | Release-specific limitations and security concerns |
| `FIELD-MANUAL.md` | Operational procedures, commands, and recovery |
| `build/README.md` | Build and artifact information |

The source files remain authoritative for implementation details. This document explains the architectural history and research direction; it does not replace the source, test suite, or field manual.

---

# 10. Closing statement

The development path began with one bootable image and expanded outward: sound, physical communication, nested operating systems, hardware discovery, persistent faces, language execution, live feedback, and finally firmware from reset.

The next stage should not be defined by adding the greatest number of features.

It should be defined by turning the most important architectural claims into repeatable experiments.

The immediate priorities are:

1. Preserve and measure the analog self-feedback reference.
2. Establish exactly which native TempleOS facilities remain unsupported.
3. Formalize hardware and DMA ownership.
4. Remove the digital hatch's throughput bottleneck.
5. Prove checkpoint portability.
6. Advance firmware research from QEMU into carefully controlled physical hardware experiments.

The long-term direction is a substrate in which firmware, hardware, operating environments, programs, and persistent state can be represented and examined through a common execution model.

That is the hypothesis this project should now test, one reproducible stage at a time.

