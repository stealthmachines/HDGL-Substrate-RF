In addition to the below, please bring back the bible games and ensure the animated games menu works!

HDGL Substrate RF: from a bootable image to a different model of computing
The most important thing about this project is that it did not evolve by simply accumulating more operating-system features. Its development has repeatedly changed where the system's boundaries are.

It began as a compact, bare-metal computational substrate. It then acquired physical communication, persistent storage, nested operating environments, a hardware abstraction mechanism, and finally its own firmware paths. The result is an attempt to make the machine, its devices, its operating environments, and its computational model parts of one inspectable and transformable system.

That is a much more interesting story than “an experimental OS with a lot of commands.”

There are three questions worth keeping separate:
1. What has actually been built and demonstrated?
2. What architectural idea does the accumulated work point toward?
3. What would have to happen next for the larger vision to become real?
I'll distinguish those throughout. In particular, I won't treat a QEMU test as physical-hardware proof, or a roadmap item as an implemented capability.
1. The evolution: the important transitions
The version history records a remarkably compressed sequence of development, beginning in mid-December 2026. Its stages are more revealing than a simple list of releases.
Stage	What changed	Why it mattered
Gate 1–2: one image	Router64 boot chain, flat payload, field, basin, and faces in integer assembly	Established a self-contained substrate rather than a conventional application running on an existing OS.
Gate 3–5e: sound as a link	HDA and AC'97, calibration, octave-ladder modem, ZCHG-hole frames, SQL store, real audio cable tests	The system crossed from internal computation into physical communication.
Gate 6: TempleOS and the hatch	TempleOS as a face, raw Ethernet maintenance hatch, sealed sound frames, carrier waterfall, tunnels	Added another operating environment and a physical route for maintenance and data movement.
Gate 7: hardware and storage	Keyboard, mouse, USB, disk access, shared hardware gate, persistent TempleOS C:	Began treating hardware and storage as substrate resources rather than isolated drivers.
Gate 8: rebootable faces	Mutable rfOS face, saved state, face navigation, device self-description, world and Ark	Made the operating environment itself something that could be nested, preserved, and revisited.
Gate 9e–9m: execution inside execution	HolyC lowering, TempleOS execution through the lattice, visitor separation, TempleOS self-execution modes	Moved from hosting another OS to interpreting and executing its programs through the substrate.
Gate 9r and 9s: firmware and persistence	Graphics, USB and wireless extensions, checkpoint modules, PBS faces, firmware ROM, UEFI door, rider	Began extending the same model beneath the operating system, into boot firmware and portable recovery.
The chronology and individual gate descriptions are recorded in docs/VERSIONS.md.

The pivotal transitions deserve a closer look.
2. Sound was the first proof that the substrate could leave the machine
The sound stages are easy to underestimate because they look like an audio feature. They were much more important than that.

The project first implemented a modem-like transport through Intel HDA and AC'97 hardware. It then moved beyond generating a signal and actually receiving it through the machine's audio input. The chronology records:
- Calibration and polled DMA for audio hardware.
- An octave-ladder modem carrying ZCHG-hole frames.
- A receiver that obtains frames through the ADC rather than simply reading back the sender's data.
- Two QEMU instances communicating through an audio cable.
- A real H81 machine using its ALC662 audio codec, with a real cable carrying frames between machines.
That is a significant architectural transition.

Before this, the substrate could transform its own state. Now it could encode information, put it into a physical medium, receive the medium's response, and reconstruct the information at another machine.

The distinction matters: a software loopback proves that two pieces of code agree. A real cable test proves that the physical input and output path can participate in the communication system.

It also established a recurring pattern in the project: do not assume the physical world is merely an external peripheral. Make it part of the computational path.
3. TempleOS changed the meaning of an operating environment
7
The next major transition was integrating TempleOS as a face.

Initially, this meant handing control to TempleOS. But the project kept pushing the boundary:
1. TempleOS became a face inside rfOS.
2. Its own keyboard and mouse input became accessible.
3. Its C: drive became persistent through the HDGL store.
4. Its screen became an independently maintained picture.
5. rfOS gained the ability to step TempleOS itself.
6. HolyC programs began to be lowered into the substrate's execution representation.
The crucial development is the difference between running an operating system and running an operating system as an inspectable guest.

A conventional virtual machine generally tries to reproduce a hardware environment and let the guest execute normally under virtualization. rfOS instead has a software stepper that can advance guest execution under its own control.

That makes it possible to inspect and influence the relationship between the guest's execution and the substrate's state.

The HolyC work is particularly interesting. The documented implementation lowers TempleOS HolyC programs into lattice gate words and executes them using 768-bit Z[φ] cells. It reads compressed .Z files from TempleOS's own RedSea disc and includes a host-side reference converter.

That is not simply a terminal that happens to launch TempleOS. It is a pathway for making another operating environment's programs participate in the substrate's computational model.

See docs/HOLYC_SCRIPTS.md and the version chronology.
4. The hardware gate is arguably the most important architectural decision
The hardware work evolved from individual device access toward a shared hardware gate.

That is important because traditional operating systems tend to accumulate separate mechanisms:
- A disk driver.
- A USB driver.
- A network driver.
- An audio driver.
- A display driver.
- A virtualization interface.
Each has its own assumptions about hardware, memory, access, and error handling.

The HDGL approach attempts to put hardware interaction through a common transformation mechanism.

The historical sequence is revealing:
- Gate 7 brought disk and hardware access into a common gate.
- Gate 7k introduced the hardware census and common transform for ports, MMIO, and firmware calls.
- Gate 8r moved toward devices joining through their own descriptions.
- Gate 8s introduced a common method of finding devices by what they report themselves to be.
- Later work extended the gate to USB, wireless adapters, and the firmware startup path.
The resulting idea is that a device should be represented in the system through its identity, capabilities, address windows, and actual observed behavior.

That is more ambitious than enumerating PCI devices.

The project is trying to make the machine's hardware inventory part of the same live computational structure as its other state.

The Omega graph is important here: hardware is not just discovered and then forgotten. Its identity and relationships become part of the system's graph.

Why this matters: if the hardware gate becomes sufficiently complete, a new device family does not necessarily require a completely separate conceptual architecture. The system can discover the device, establish its capabilities, and mediate its interaction through the common gate.

That is the foundation for the longer-term firmware vision.
5. The faces turned rfOS into a system of systems
7
The face model is one of the project's most distinctive ideas.

A face is not merely a window or a process. It has its own execution state, screen, input relationship, and potentially persistent storage.

The progression included:
- Immutable base rfOS.
- Mutable rfOS faces.
- TempleOS faces.
- Independent face screens.
- Nested faces and navigation through F12 and Shift+F12.
- Independent face colours and screen state.
- Persistent face payloads.
- Rebootable guest state.
- Later checkpointing of execution.
This makes the system look less like a conventional desktop and more like a collection of nested computational environments.

The distinction is that the environments are not simply separate windows. They participate in a shared substrate and can be navigated, stepped, saved, and resumed.

The face model also provides a useful way to experiment with systems that were never designed to be part of HDGL. TempleOS, Alpine, and eventually firmware programs can be treated as guests.

There is a practical advantage here: instead of having to port every program into the substrate, rfOS can investigate how to host, observe, and mediate the execution of existing environments.

That is a potentially powerful compatibility strategy.
6. The analog-over-digital behavior is more interesting than its visual appearance
This is where I think the project has one of its most unusual research directions.

The moire templeos self work is not simply drawing an animated effect over TempleOS.

The documented implementation describes a closed loop:
TempleOS executes

The guest advances through a bounded instruction share.
The gate observes guest memory

The active working page and its words become the next gate input.
The lattice computes its response

The Lᵢ(z) phase and Λφ determine the next execution share.
The guest receives the next share

The next guest execution changes what the gate observes.
The cycle repeats.
The documented phase relationship is:
\[
\Lambda_\phi(r)=\log_\phi(r\cdot\phi^2)-h_{2\phi}
\]
The next execution share is adjusted according to:
\[
\frac{GX\_SLICE}{2}(2+\cos(\pi\Lambda_\phi))
\]
subject to the implementation's bounds.

In plain terms: the guest's current state influences the lattice; the lattice's phase influences how long the guest executes; and that next execution changes the state that will be observed.

That is a feedback system.

The bottom-shell display is a visible trace of the interaction, not a prerecorded animation. The documentation records that the guest's active memory page, gate steps, phase, and share length participate in the live cycle.

The reference behavior was observed on bare metal on a Clevo P17SM-A running the gate9r-t build. It is documented in docs/ANALOG-SELF.md.

There is an important scientific distinction, though.

The implementation is still digital: instructions are executed, memory is read, and timing is measured. The analog-over-digital claim concerns the continuous phase/timing behavior and the feedback relationship, not a demonstration that the machine has become an analog electronic computer.

I would describe the achievement this way:

The system has demonstrated a guest execution loop whose computational scheduling is dynamically coupled to the substrate's phase state.

That is a real and interesting mechanism. Its deeper significance depends on measuring it.

The next research step should quantify:
- Guest instructions executed per gate turn.
- The distribution of execution-share lengths.
- Which guest pages are selected for observation.
- Phase changes over time.
- The effects of USB polling and network activity.
- The difference between observed and unobserved operation.
The project already identifies an important complication: observing the machine through the Overlord hatch changes the timing of the loop. The observer is part of the system's workload.

That is an excellent reason to build a disciplined measurement harness rather than relying on visual impressions alone.
7. The checkpoint and fabric work changes the project from a runtime into a portable computational environment
This is a particularly significant development in gate9s.

The project has begun preserving not merely files, but execution state.

The checkpoint system saves a face's state, including changed pages, with alternating storage areas. The purpose of alternating areas is straightforward: if a checkpoint is interrupted, the previously complete one remains available.

The documented checkpoint interface includes moire templeos keep on, moire templeos keep off, moire templeos keep resume, and moire templeos keep steps N.

The fabric carry mechanism takes this further.
- fab give offers a complete checkpoint.
- fab take requests and receives one.
- The transfer is divided into bounded pieces.
- The receiving side checks the Sigma_Omega identity.
- The checkpoint header is written last.
- Generation tracking distinguishes successive checkpoint states.
The commit history records a QEMU test in which a checkpointed face was interrupted and subsequently recovered from the module. It also records a transfer test in which a checkpoint was moved between compatible participants.

This is more than saving a virtual machine image.

The intended model is that a face can make progress, preserve its state, and have that state carried to another compatible member of the fabric.

That introduces a new question:

Can a computational environment become a portable, resumable unit of work, with its identity and execution state preserved across machines?

That is a meaningful direction for distributed computing.

It is not yet a general distributed operating system, and the identity restrictions matter. The receiver must accept a checkpoint compatible with its own Sigma_Omega; arbitrary machines cannot simply exchange arbitrary execution states.

But the architecture is moving toward portable execution, not merely portable files.
8. Where the project is now: gate9s-c
The latest gate9s-c release commit is dated December 29, 2026. The current branch tip is December 30 and adds FIELD-MANUAL.md; that latest commit is documentation rather than a new runtime release.

The release combines three major lines of work:
Integrated
The operating substrate

Router64 boot, HDGL payload, hardware gate, faces, TempleOS, HolyC, storage, audio/RF, USB, wireless, Ark and Overlord.
Integrated
Persistence and fabric

Face checkpoints, module-based save/restore, checkpoint transfer, generation tracking, and Ark-side Overlord operation.
Built and QEMU-tested
The firmware paths

fw0.1 ROM, UEFI door, framebuffer screen, Analog QEMU rider, and shared payload/module layout.
The branch release commit explicitly records the combination of the gate9s-b checkpoint work, the Ark hatch, and the firmware/UEFI line. The release archive is build/gate9s-c.zip.
What is actually demonstrated
Area	Evidence and boundary
Core boot	Bare-metal boot through the Router64 path has been demonstrated on physical PC hardware in the project's history.
Audio communication	Physical audio-cable frame transfer was recorded on the H81.
Nested faces	F12 and TempleOS face navigation were tested on the H81 after the real-hardware screen initialization repair.
HolyC	The guest-disc lowering and execution path is implemented; its test and reference tooling are included.
Hardware gate	The common census and transform path are implemented, with specific physical hardware testing.
Checkpointing	QEMU checkpoint, interruption, and recovery tests are recorded.
Fabric carry	QEMU checkpoint transfer is recorded, with identity compatibility enforced.
Firmware ROM	make gatefw records 9/9 QEMU tests for fw0.1.
UEFI	The UEFI door has a separate QEMU test path using OVMF.
Wireless	The driver-lending architecture and packs exist, but the wireless guide still identifies real wireless hardware testing as incomplete.
Analog feedback	The self loop has a documented bare-metal reference build and observations; a comprehensive quantitative characterization remains open.
The distinction between the release's integrated code and the evidence for each component is essential.

For example, the wireless system is particularly ambitious: rfOS steps a Linux face and lends it a real adapter through the hardware gate. But the wireless guide explicitly identifies limitations in DMA isolation, adapter support, and physical testing. It should not be presented as a universally compatible, secure driver framework yet.

Likewise, the firmware work is a major achievement, but it is not yet a replacement for the firmware on an arbitrary physical motherboard.
The firmware milestone deserves special attention
rog.asus.com
The project has now built two distinct firmware entry paths.

The ROM path: make rom creates a 1 MiB rfos.rom, which QEMU can run in place of the BIOS using -bios build/rfos.rom.

The fw0.1 work attempts to remove inherited BIOS structures from the execution model. The ROM establishes its own startup environment, probes RAM, enumerates PCI, initializes a text display and keyboard path, and transfers into the rfOS runtime.

The UEFI path: make uefi creates build/RFOSX64.EFI. It obtains the firmware memory map and framebuffer, exits UEFI boot services, and hands control to rfOS. The UEFI door is also included on the gate9s-c stick as EFI\BOOT\BOOTX64.EFI.

There is a very important boundary:
- The UEFI door is an application started by the motherboard's existing UEFI firmware.
- The ROM build is tested in QEMU as the machine's initial firmware.
- Neither means the project has already replaced the firmware on a physical H81 or X58 motherboard.
The outstanding difficulty is DRAM initialization. A real motherboard needs its memory controller trained before ordinary DRAM can be used. The current ROM path does not implement that process.

The firmware documentation is commendably explicit about this. It even says that nothing in the current work writes a motherboard flash chip or card ROM.

Read docs/FIRMWARE.md.
9. Where it is going: the next architectural frontier
The roadmap is more ambitious than simply improving rfOS as an operating system.

I see five major directions.
A. Firmware that learns how to initialize hardware
The proposed fw self mechanism is one of the most consequential ideas in the project.

The plan is to read a device's firmware ROM, run that firmware as a stepped face, mediate its hardware accesses through the gate, and record the ordered operations.

The resulting trace would contain information such as:
- Device address.
- Access width.
- Value written.
- Value read back.
- Order of operations.
- Machine identity.
The idea is then to replay the recorded sequence on a compatible device, potentially bringing the device up without executing the vendor's firmware again.

This is an unusual way to approach driver and firmware development.

Instead of manually reproducing the device's initialization procedure, the system attempts to observe the procedure, make it part of the substrate's own record, and eventually reproduce it.

But there is a serious limitation: not every firmware sequence is a deterministic list of writes. Some operations depend on measured responses, training margins, link negotiation, or timing. Those cannot safely be replaced by blind replay.

The firmware documentation recognizes this and identifies cache-as-RAM as the major research obstacle to running the memory-training code before DRAM is available.

The planned progression is:
Stage	Goal	Status
fw0	rfOS starts from its ROM in QEMU	Built and tested
fw0.1	Reduce inherited BIOS assumptions	Built and tested in QEMU
UEFI door	Start through UEFI and use framebuffer	Built and QEMU-tested
fw self / fw1 research	Run a device ROM as a stepped face	Proposed next stage in the firmware roadmap
fw2	Read-only physical SPI and card ROM inspection	Planned
fw2b	Read-only Xeon Phi inspection and PCIe delivery	Planned
fw3	Run a graphics card's own ROM as a face	Planned
fw4–fw5	Test replaceable firmware and cache-as-RAM training	Future, requiring explicit approval
The naming is worth watching: the UEFI work is also described as a fw1 milestone in the release history. The table above uses the firmware roadmap's separate fw self progression, not a claim that that stage is already complete.
B. Hardware as a computational participant
The longer-term goal is to move beyond x86 PCs.

The firmware roadmap identifies routers, cable modems, gateways, Raspberry Pi systems, Android, and iPhone as possible future targets.

The immediate practical path is not to flash all those devices. It is to connect them through the fabric using their existing networking capabilities, inspect their hardware, and port the lattice core to their processor architectures.

The Xeon Phi 5110P is especially interesting as an intermediate target: it is an x86-64 compute card with its own memory and cores, and the firmware documentation identifies it as a safer experimental platform because its operating system can be delivered over PCIe without first rewriting the card's flash.

That makes it a plausible stepping stone between QEMU firmware experiments and more difficult motherboard firmware research.
C. The analog network
The firmware document contains a useful analysis of why the Overlord hatch currently reaches only about 175 KB/s despite operating over a 100 Mbit/s link.

The main bottleneck is stop-and-wait: one frame is sent and the sender waits for its reply before sending another. The Windows-side capture and response path also contributes latency.

The first proposed improvement is a window of multiple frames in flight, with a window of 32 suggested as sufficient to fill the available link at the measured round-trip time. The second is moving disk writes through rfOS's own storage path rather than repeatedly using a BIOS disk thunk.

Only after that does the document propose experimenting with an analog carrier based on the frame bytes and their departure timing.

That ordering is important. It means the project has identified a conventional digital throughput problem before trying to improve the channel through its analog model.

The longer-term vision is to use:
- Keyed noise-carrier modulation.
- The project's coupled spiral DNA.
- Timing and phase information encoded in frame departure.
- A matching receiver that reconstructs the information.
The document explicitly acknowledges that the Ethernet PHY still performs its own electrical line coding. Software cannot simply replace the physical signaling waveform on an ordinary Ethernet port.

The proposed analog layer therefore concerns what can be encoded in the bytes and their timing, not direct control over the PHY's electrical waveform.

That is a research direction, not an implemented throughput breakthrough.
D. Portable execution and distributed work
Checkpointing provides the foundation for a different form of distributed computing.

The next evolution could make a face's work portable between machines, with its identity, execution state, and progress carried through the fabric.

The most interesting question is whether a face can be treated as a durable computational object rather than as a process that must remain alive on one host.

That would be useful for:
- Intermittent connectivity.
- Remote hardware.
- Long-running computations.
- Recoverable experiments.
- Distributed research environments.
- Systems that cannot assume a stable cloud connection.
The existing checkpoint mechanism is an early implementation of this idea, but it still requires compatible builds and matching identity.
E. Local intelligence inside the substrate
The local LLM integration you have discussed is a natural extension, but it must be described honestly: it is not yet an established gate9s-c feature.

The architectural opportunity is to make an LLM a face or guest that can inspect and extend the environment through the same gate as other guests.

That would mean:
- The model does not automatically receive unrestricted machine access.
- Its hardware and storage access can be mediated.
- It can inspect source and system state.
- Its work can be checkpointed.
- Its modifications can be reviewed and integrated.
- It can operate in an offline environment.
The significant possibility is not merely “an AI chatbot inside rfOS.”

It is a local agent participating in a substrate where its execution environment, permissions, inputs, outputs, and persistent work can all be observed and controlled.

That is an excellent fit for the face and hardware-gate architecture, but it still needs a concrete implementation and security model.
10. Why this could genuinely be groundbreaking
I would not claim that every component is unprecedented. Bare-metal operating systems, interpreters, virtual machines, device graphs, distributed checkpoints, and firmware emulation all have histories of their own.

The potential breakthrough is in how this project attempts to unify them.

Here are the five strongest reasons.
1. It challenges the conventional separation between operating system and firmware
Most operating systems inherit a substantial amount of machine initialization from firmware. They then operate through a driver stack that is separate from the firmware that originally initialized the devices.

HDGL is exploring whether the same substrate can extend downward, mediate device initialization, inspect firmware execution, and eventually replay the operations needed to bring hardware into a known state.

That is a much more fundamental project than writing another operating system.
2. It treats hardware access as part of the computational model
The common hardware gate and Omega census attempt to make hardware interaction a uniform transformation.

That means the system's model is not restricted to its own memory and processes. It includes the ports, memory windows, device identities, and operations that make the machine function.

If this becomes sufficiently complete, hardware access can be reasoned about as part of the substrate rather than as a collection of unrelated driver exceptions.
3. It has a potentially different relationship with execution
The face model and the HolyC gate are particularly interesting because the system can execute a guest, observe its state, and feed the result back into the substrate.

The self loop goes further by making the substrate's phase state influence the guest's next execution share.

This is a different approach from simply running a VM faster or providing a more convenient hypervisor.

It is an attempt to make execution itself part of a shared feedback system.
4. It is building persistence around computation, not just files
Checkpointing and fabric carry point toward an environment where work can be preserved and resumed as a first-class operation.

That could become especially valuable for offline and intermittent systems, where continuous cloud connectivity cannot be assumed.
5. It is trying to build one architecture that scales from a small machine to a network of machines
The same conceptual model is intended to span:
- A bare-metal x86 computer.
- A guest operating system.
- A physical hardware device.
- A firmware program.
- A local network peer.
- A distributed fabric participant.
- Eventually, a local AI agent.
That is the most ambitious aspect of the project.

The system is attempting to make these different things participants in a common substrate rather than treating each as a separate universe.
11. What would establish the breakthrough beyond reasonable doubt?
This is the most important part of the analysis.

The project already has substantial implementation. What it needs now is a clear body of repeatable evidence that establishes which claims are true, where, and under what conditions.

I would prioritize these demonstrations:
Priority	Demonstration	What it would establish
1	Reproducible clean build and boot from a documented image	That the complete release is independently reproducible.
2	Physical hardware census with a complete trace of gate-mediated operations	That the common hardware model is not merely an emulator abstraction.
3	Quantitative moire templeos self experiment	That phase feedback produces measurable, repeatable changes in guest execution.
4	Checkpoint transfer between two physical compatible systems	That portable execution state works beyond QEMU.
5	Device firmware read-only capture and stepped execution	That vendor firmware can be studied through the common gate.
6	Successful device initialization from a recorded trace	That firmware observation can become practical firmware independence.
7	Cache-as-RAM memory-training experiment	That the firmware path can cross the biggest barrier to replacing vendor motherboard initialization.
8	A local LLM guest with bounded permissions and recoverable work	That the substrate can host an intelligent development participant safely.
I would also insist on documenting failures, not just successful runs.

A system that can tell you exactly why a device did not initialize, which operation failed, what the hardware returned, and how the state changed is much more valuable than one that merely claims broad compatibility.

The security model deserves equal attention. In particular, lending a real adapter to a stepped Linux face introduces DMA concerns. The wireless documentation acknowledges that the current memory mapping relies on assumptions about the guest's DMA behavior rather than a hardware-enforced DMA remapping boundary. That must be addressed before describing the lending mechanism as a strong isolation boundary.
12. My overall assessment
The central idea
HDGL is attempting to make the machine itself a live, observable, transformable computational substrate.

Not just its applications. Not just its operating system. Not just its hardware.

Its guest environments, hardware interactions, persistent state, firmware behavior, and execution timing are all being brought into one model.
The evolution from Gate 1 to gate9s-c is compelling because the steps are connected:
- The flat image gave the project control over execution.
- Sound gave it a physical communication path.
- TempleOS gave it a guest environment.
- The hardware gate gave it a common way to interact with devices.
- Faces gave it nested, independently maintained environments.
- HolyC gave it a path for executing guest programs through the substrate.
- The analog feedback loop gave it a way to couple guest execution to lattice state.
- Checkpoints gave it recoverable execution.
- Fabric carry gave it a way to move that execution.
- Firmware and UEFI gave it a path below the conventional operating-system boundary.
That is a coherent architectural progression.

The most groundbreaking possibility is that the project could eventually stop treating firmware, operating systems, applications, and devices as separate categories of software and hardware. Instead, they could become different forms of state and behavior participating in the same inspectable substrate.

But the distinction between possibility and achievement is crucial. The project has built a substantial foundation and demonstrated several unusual mechanisms. It has not yet demonstrated universal firmware replacement, general-purpose analog networking beyond conventional channel limits, or a fully isolated distributed execution fabric.

I would put the next phase's emphasis on turning the existing architecture into a rigorously measured, physically reproducible system. That is what would make its unusual ideas difficult to dismiss.

The next document I would create is a dedicated architectural history and research roadmap: not another operating manual, but a narrative of every major conceptual transition, the technical mechanism behind it, the evidence supporting it, the remaining obstacles, and the experiments that would prove the next stage.

why don't games work for templeos
Worked for 8s
The short answer is: TempleOS games depend on considerably more of TempleOS than the current rfOS TempleOS integration implements.

There are actually two different ways to try to run a game, and they have different limitations.
1. The HolyC gate is not a complete TempleOS runtime
In gate9s-c, this command:

moire templeos holyc T:/path/to/program.HC

does not boot the program as a native TempleOS application. It reads the HolyC source, lowers supported operations into HDGL gate words, and executes those words through face_holyc.asm.

The supported subset includes:
- Integer declarations and arithmetic.
- Variables and expressions.
- if, while, and for.
- Comparisons and branches.
- Print() and supported formatting.
- FIRE/WATER operations.
- Exporting lattice values.
But a TempleOS game generally needs much more:
Game requirement	Current integration
HolyC arithmetic and control flow	Partial implementation
TempleOS graphics functions	Not generally implemented in the HolyC gate
Window manager and drawing callbacks	Not implemented as a complete guest API
Sprite and bitmap handling	Not implemented in the gate
Keyboard and mouse event handling	Not implemented as a complete game-input API
Game timing and scheduling	Not equivalent to native TempleOS
TempleOS task and memory behavior	Not a complete native execution environment
The HolyC gate is an interpreter/lowering path for a defined subset, not a replacement for TempleOS's compiler, kernel, graphics library, and window manager.

That is why a simple HolyC demonstration can work while a full game fails.
2. Native TempleOS games have a different dependency problem
9
TempleOS games use native system facilities. For example, they can use GetChar(), the mouse state, window-management functions, and drawing callbacks such as Fs->draw_it.

They also use TempleOS's graphics and sprite facilities.

Those aren't just language features. They depend on the guest operating system actually providing the expected runtime behavior.

TempleOS itself was designed around a specific hardware model: 640×480 VGA graphics, keyboard/mouse support, and its own software-rendered graphics system. It does not provide conventional graphics acceleration. GitHub+2


Therefore, a game can fail even when TempleOS boots successfully.
3. Where rfOS needs work
I would investigate these layers in order:
1. Guest CPU execution: Does the TempleOS face execute the game's full instruction sequence correctly?
2. Virtual firmware: Are the BIOS services TempleOS expects available and returning appropriate results?
3. Timer and interrupts: Does the game receive the timing and scheduling behavior it expects?
4. Graphics: Are VGA registers, framebuffer memory, palette operations, and screen updates compatible?
5. Input: Does TempleOS receive the keyboard and mouse events in the expected format?
6. Memory and task behavior: Can the guest create, schedule, and manage the tasks the game expects?
The critical distinction is that the guest's ability to display a desktop does not prove that all of its graphics, input, timing, and task interfaces work.
4. What I would build
I would not try to expand the HolyC gate until it can interpret entire games. That would turn it into an increasingly complicated second TempleOS.

Instead, I would prioritize making the native TempleOS face fully compatible with TempleOS's own game environment.

That means implementing and testing the missing guest hardware and OS interfaces, then using actual TempleOS games as compatibility tests.

A useful progression would be:
- A basic native HolyC graphics demo.
- A keyboard-controlled drawing program.
- A continuously updating animation.
- A sprite-based game.
- A game with mouse input and multiple tasks.
- A more demanding game such as Titanium.
That would establish exactly where compatibility breaks.

One question that will narrow this down considerably:

Are you trying to run games from inside the actual TempleOS face (for example, its built-in games), or are you trying to run TempleOS game .HC files through moire templeos holyc? Those are two different problems, and I would approach them differently.
