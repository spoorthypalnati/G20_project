# G20 — T20 Timer and Interrupt Controller (SoC Side)

**Team Members:**
1. Palacharla Srinija — 250102068
2. Palnati Spoorthy — 250102069
3. Neerati Priyanka — 250102064
4. Kallakuri L V Lasya Priya — 250102046

**Module Owner (Integration Questions):** Palnati Spoorthy

---

## 1. Files

| File | Function Performed |
| :--- | :--- |
| `rtl/timer.v` | Machine timer: 32-bit `mtime`/`mtimecmp`, prescaler, shadow read of the high half, registered `irq_timer`, `tick` pulse (slave 3, base `0x8200`) |
| `rtl/intc.v` | External interrupt controller: 8 sources, level/edge mode, W1C pending, enable, CLAIM priority encoder, registered `irq_ext` (slave 4, base `0x8300`) |
| `tb/tb_timer.v` | Self-checking unit testbench for the timer (`T20-1` – `T20-4`, `ready == req` monitor) |
| `tb/tb_intc.v` | Self-checking unit testbench for the INTC (`T20-5` to `T20-7` and additional tests) |
| `timer_intc.h` | C-style register header for the demo programs |
| `Makefile` | `make test` runs both unit testbenches with `iverilog`; `make lint` runs `verilator --lint-only -Wall` on both modules |
| `tb/bus_checker.v` | Bus interface checker used by both testbenches |
| `rtl/rv16_defs.vh` | RV16 definitions included by the INTC testbench |
| `doc/G20_README.md` | This documentation file |
| `doc/G20_wave_timer.png`, `doc/G20_wave_intc.png` | Waveform screenshots (relevant to Section 4) |
| `doc/timer_UtilizationReport.pdf`, `doc/timer_timingReport.pdf`, `doc/intc_utilizationReport.pdf`, `doc/timing_intc.pdf` | Vivado synthesis / implementation reports (relevant to Section 5) |

---

## 2. Ports

Both modules use the standard slave port, and all ports are implemented.

| Port | Dir | Width | Description | Module |
| :--- | :---: | :---: | :--- | :---: |
| `clk`, `rst` | in | 1 each | Clock; synchronous active-high reset | Both |
| `req`, `we` | in | 1 each | Request, write enable | Both |
| `addr` | in | 16 | Byte address | Both |
| `wdata` | in | 16 | Write data | Both |
| `be` | in | 2 | Byte enables (`be[0]` = low byte) | Both |
| `rdata` | out | 16 | Read data (combinational) | Both |
| `ready` | out | 1 | Zero wait state: `ready = req` | Both |
| `irq_timer` | out | 1 | Registered, to `csr_file` (`mip.MIP`) | Timer |
| `tick` | out | 1 | One-cycle pulse per `mtime` increment | Timer |
| `irq_src` | in | 8 | Peripheral interrupt lines: `0` UART RX, `1` UART TX, `2` GPIO buttons, `3–7` reserved | INTC |
| `irq_ext` | out | 1 | Registered, to `csr_file` (`mip.MEIP`) | INTC |

### Register Maps

#### Timer (Slave 3)

| Addr | Name | R/W | Behaviour | Reset |
| :--- | :--- | :---: | :--- | :---: |
| `0x8200` | `MTIME_LO` | RW | `mtime[15:0]`; a read latches `mtime[31:16]` into the shadow register | `0x0000` |
| `0x8202` | `MTIME_HI` | RW | Read: shadow; Write: `mtime[31:16]` | `0x0000` |
| `0x8204` | `MTIMECMP_LO` | RW | `mtimecmp[15:0]` | `0xFFFF` |
| `0x8206` | `MTIMECMP_HI` | RW | `mtimecmp[31:16]` | `0xFFFF` |
| `0x8208` | `PRESCALE` | RW | Cycles per tick $- 1$ | `0x0031` |
| `0x820A` | `CTRL` | RW | Bit `0` = `EN` | `0x0001` |

#### Interrupt Controller (Slave 4)

| Addr | Name | R/W | Behaviour | Reset |
| :--- | :--- | :---: | :--- | :---: |
| `0x8300` | `PENDING` | R/W1C | Bits `7:0`; writes affect only edge-triggered bits | `0x00` |
| `0x8302` | `ENABLE` | RW | Bits `7:0` | `0x00` |
| `0x8304` | `TRIGGER` | RW | Bits `7:0`, `1` = edge, `0` = level | `0x00` |
| `0x8306` | `CLAIM` | RO | $1 + \text{index}$ of the lowest-numbered pending and enabled source, `0` if none | `0` |

---

## 3. Design

### Machine Timer
*(Block diagram is available in `schematic_timer.pdf`)*

- **Prescaler:** `pcnt` counts from `0` to `PRESCALE`. When `pcnt == prescale` (asserting `tick`), it resets to `0` and `mtime` increments. Thus, `mtime` increments every $\text{PRESCALE} + 1$ cycles. While `EN = 0`, `pcnt` and `mtime` hold their values and `tick` remains `0`.
- **PRESCALE Write Restarts `pcnt`:** Writing to `PRESCALE` resets `pcnt` to `0`. Without this, writing a `PRESCALE` smaller than the current `pcnt` would stall `mtime` until `pcnt` wraps around (up to $65,536$ cycles).
- **Registered Interrupt (`irq_timer`):** `irq_timer` is a flip-flop holding `mtime >= mtimecmp` (unsigned, across both 16-bit halves). It rises one cycle after the comparison evaluates to true and falls one cycle after software writes a larger `mtimecmp`, matching the task sheet timing diagram.
- **Consistent 32-bit Read:** Reading `MTIME_LO` copies `mtime[31:16]` into `shadow` on the clock edge completing the transfer (`req & ~we` only). The subsequent `MTIME_HI` read returns `shadow` rather than the live value, preventing a carry between the two reads from corrupting the 32-bit result.
- **Writes Beat Counting:** If a bus write and a `tick` occur in the same cycle, the written byte lanes take priority. Byte enables are honoured per lane. Software should set `EN = 0` before writing `mtime` if exact values are required.
- **Address Decode:** Decodes `addr[3:1]` only (the bus decodes upper bits), causing the six registers to repeat every 16 bytes within the 256-byte window. Offsets `0x0C` and `0x0E` read `0` and ignore writes. `rdata` is `0` when `req = 0`.

### Interrupt Controller (INTC)

- **Eight Interrupt Sources:** `irq_src[7:0]` carries the eight external interrupt inputs, each representing a distinct source with independent enable and trigger-mode configuration.
- **Trigger-Mode Selection:** The `TRIGGER` register configures source detection (`0` = level-triggered, `1` = rising-edge-triggered).
- **Level-Triggered Pending Status:** For sources in level mode, pending status directly mirrors `irq_src`, remaining high while the input is asserted and clearing when deasserted.
- **Edge-Triggered Pending Status:** The previous input state is stored in `src_d`. Rising edges are detected via `irq_src & ~src_d` and latched into `edge_pend`, retaining the pending state even after the input returns low.
- **Write-One-to-Clear (W1C):** Writing `1` to a bit in `PENDING` clears the corresponding edge-triggered pending bit; writing `0` has no effect. W1C applies exclusively to edge-triggered sources.
- **Set Priority Over Clear:** If a rising edge and a software W1C occur in the same clock cycle, the new edge is retained by applying the newly detected edge after the clear logic.
- **Interrupt Enable:** The `ENABLE` register masks pending sources; a source contributes to the interrupt output only when `pending & enable` is true.
- **Priority Encoder and `CLAIM`:** `CLAIM` reports the lowest-numbered pending and enabled source as $\text{index} + 1$ (e.g., source `0` returns `1`, source `1` returns `2`). If no enabled interrupt is pending, `CLAIM` returns `0`. Reading `CLAIM` does not clear the pending bit.
- **Registered Interrupt Output:** `irq_ext` is updated on the rising clock edge based on the combined `pending & enable` status, asserting when at least one enabled interrupt is pending.
- **Address Decoding:** Mapped starting at `0x8300`, selecting `PENDING`, `ENABLE`, `TRIGGER`, and `CLAIM` via `addr[2:1]`. Unmapped offsets return `0`, and the upper byte of `rdata` is always `0`.

---

## 4. Verification

The timer and interrupt controller are verified using separate self-checking Verilog testbenches that perform register read/write transactions, verify expected outputs, and utilize a bus checker to monitor slave interface compliance.

### Timer Testbench (`tb/tb_timer.v`)

| Test | Description |
| :--- | :--- |
| `T20-1` | Verifies reset values of timer registers and byte-enable write operations for `PRESCALE`. |
| `T20-2` | Verifies consistent 32-bit `mtime` reads using the shadow register, including counter carry between low-half and high-half reads. |
| `T20-3` | Verifies prescaler operation with values `0`, `1`, and `49`, timer enable/disable behaviour, and `tick` generation. |
| `T20-4` | Verifies timer interrupt generation when `mtime` reaches or exceeds `mtimecmp`, deassertion after updating the compare value, and equality boundary behaviour. |
| `T20-8` | Uses `bus_checker` to verify the timer slave interface and checks that `ready == req` on every positive clock edge. |

### Interrupt Controller Testbench (`tb/tb_intc.v`)

| Test | Description |
| :--- | :--- |
| `T20-5` | Verifies level-triggered interrupt detection, pending status behaviour, and interrupt enable control. |
| `T20-6` | Verifies edge-triggered interrupt detection, pending-bit retention, W1C clearing, simultaneous edge detection and software clearing, and W1C immunity for level-triggered sources. |
| `T20-7` | Verifies `CLAIM` priority selection (lowest-numbered pending and enabled source, or `0` when none is pending). |
| Additional | Checks `CLAIM` read-only behaviour, byte-enable handling, and reads from unmapped addresses. |
| `T20-8` | Uses `bus_checker` to verify the INTC slave interface. |

The timer testbench uses a `check` task to compare actual versus expected values, while the INTC testbench uses dedicated tasks for register writes, register reads, and interrupt-output checks. Any mismatch reports an error and increments the error counter.

### Bus Interface Checking

A `bus_checker` instance connects to the slave interface of each module (`clk`, `rst`, `req`, `we`, `addr`, `wdata`, `be`, `rdata`, and `ready`). At the end of simulation, the checker's `report` task adds its error count to the testbench total.

### Simulation Results

At the end of each testbench, the total error count determines the simulation status:
- **`PASS`**: Total error count is `0`.
- **`FAIL`**: One or more errors detected.

Generated VCD waveform files and screenshots:
- `tb_timer.vcd` — Timer simulation waveform (`doc/G20_wave_timer.png`)
- `tb_intc.vcd` — Interrupt controller simulation waveform (`doc/G20_wave_intc.png`)

---

## 5. Synthesis and Implementation

Both modules were synthesized and analysed using **AMD Vivado 2025.2** targeting the `xc7z020clg484-1` device.

### Resource Utilization

| Resource | Timer | INTC |
| :--- | :---: | :---: |
| Slice LUTs | 113 (0.21%) | 50 (0.09%) |
| Slice Registers | 114 (0.11%) | 33 (0.03%) |
| Block RAM Tiles | 0 | 0 |
| DSPs | 0 | 0 |
| Bonded IOBs | 44 (22%) | 54 (27%) |
| BUFGCTRL | 1 | 1 |

*Note: The Timer utilization report corresponds to the synthesized design, whereas the INTC utilization report corresponds to the fully placed design.*

### Timing Analysis

| Timing Parameter | Timer | INTC |
| :--- | :---: | :---: |
| WNS (ns) | $\infty$ | $\infty$ |
| TNS (ns) | 0.000 | 0.000 |
| TNS Failing Endpoints | 0 | 0 |
| WHS (ns) | $\infty$ | $\infty$ |
| THS (ns) | 0.000 | 0.000 |
| THS Failing Endpoints | 0 | 0 |

**Timing Constraints Note:** Both timing reports contain unconstrained-path warnings (114 sequential cells without a clock constraint in Timer; 33 in INTC), and I/O delay constraints are unspecified. Consequently, the reported infinite WNS and WHS values do not guarantee timing closure; full clock and I/O constraints are required for complete timing sign-off.

### Generated Reports

| Module | Report Type | File |
| :--- | :--- | :--- |
| Timer | Utilization | `doc/timer_UtilizationReport.pdf` |
| Timer | Timing | `doc/timer_timingReport.pdf` |
| INTC | Utilization | `doc/intc_utilizationReport.pdf` |
| INTC | Timing | `doc/timing_intc.pdf` |
