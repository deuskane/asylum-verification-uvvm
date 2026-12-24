<!-- README model: https://github.com/deuskane/asylum-project/blob/main/doc/readme-model.md -->
[![Version](https://img.shields.io/github/v/tag/deuskane/asylum-verification-uvvm?filter=asylum-verification-uvvm-*&label=version&color=blue)](https://github.com/deuskane/asylum-verification-uvvm/tags)
[![License](https://img.shields.io/github/license/deuskane/asylum-verification-uvvm)](LICENSE)

[![CI](https://github.com/deuskane/asylum-verification-uvvm/actions/workflows/ci.yml/badge.svg)](https://github.com/deuskane/asylum-verification-uvvm/actions/workflows/ci.yml)
[![sim](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fdeuskane%2Fasylum-verification-uvvm%2Fbadges%2Fsim.json)](https://github.com/deuskane/asylum-verification-uvvm/actions/workflows/ci.yml)

# UVVM BFMs

**Small, readable bus functional models in the style of UVVM: an APB3 master, a JTAG master and an OpenOCD `remote_bitbang` master, with a kit that connects a real OpenOCD to a GHDL simulation.**

Part of the [Asylum project](https://github.com/deuskane/asylum-project), a collection of small IP cores, written to be read and learned from.

## Table of Contents

1. [Overview](#overview)
2. [Features](#features)
3. [Block Diagram](#block-diagram)
4. [Getting Started](#getting-started)
5. [Hardware Interfaces](#hardware-interfaces)
6. [Configuration](#configuration)
7. [Resources](#resources)
8. [Theory of Operation](#theory-of-operation)
9. [Registers](#registers)
10. [Programmer's Guide](#programmers-guide)
11. [Design Verification](#design-verification)
12. [Dependencies and Related IPs](#dependencies-and-related-ips)
13. [License](#license)

## Overview

This is a verification library: it runs in a testbench, not in a chip. A bus functional model (BFM) is a set of VHDL procedures that drive a bus: one call makes one transfer, checks it and logs it.

[UVVM](https://github.com/UVVM/UVVM) has BFMs for many buses, but not for APB, JTAG and the `remote_bitbang` protocol of OpenOCD. This library adds them, with the conventions of UVVM. The repository also holds a second core, the co-simulation kit: a real OpenOCD, and GDB if you want, debugs your design while it runs in GHDL.

## Features

- APB3 master: write, read, check, with wait states, a timeout and a check of `pslverr`
- JTAG master (IEEE 1149.1): resets by TRST or TMS, instruction and data scans
- Chains of TAPs: the BFM scans one TAP, the others stay in BYPASS
- Monitor that checks the Capture-IR value of every instruction scan
- `remote_bitbang` master: the bytes that OpenOCD 0.12 sends, on an AXI-Stream or a UART line
- Conventions of UVVM: interface record, configuration record, messages, logs and alerts
- OpenOCD co-simulation kit, without any dependency

## Block Diagram

No block diagram: each BFM is one VHDL package.

## Getting Started

Add `asylum:verification:uvvm` to the `depend` list of the simulation fileset of your core (FuseSoC setup: [using an Asylum IP](https://github.com/deuskane/asylum-project/blob/main/doc/using-an-ip.md)), then call the procedures in your testbench. With GHDL, the target needs the analyze option `-frelaxed`: UVVM does not compile without it. Example with the APB BFM, 8 address bits and 32 data bits:

```vhdl
library uvvm_util;
context uvvm_util.uvvm_util_context;

library asylum_uvvm;
use     asylum_uvvm.apb_bfm_pkg.all;

  signal apb_if : t_apb_if(paddr (8-1  downto 0),
                           pwdata(32-1 downto 0),
                           prdata(32-1 downto 0)) := init_apb_if_signals(8, 32);

  -- In the architecture: inputs of the DUT from the record, outputs of the DUT to the record
  psel           <= apb_if.psel;                      -- same for penable, pwrite, pwdata
  paddr          <= std_logic_vector(apb_if.paddr);
  apb_if.prdata  <= prdata;
  apb_if.pready  <= pready;
  apb_if.pslverr <= pslverr;

  -- In the sequencer process
  apb_write(x"10", x"5A3C96E1", "Write CTRL", clk, apb_if);
  apb_check(x"10", x"5A3C96E1", "Read back CTRL", clk, apb_if);
```

## Hardware Interfaces

| BFM | Package | DUT | Interface record |
|-----|---------|-----|------------------|
| [APB](#apb-apb_bfm_pkg) | `asylum_uvvm.apb_bfm_pkg` | APB3 slave | `t_apb_if` |
| [JTAG](#jtag-jtag_bfm_pkg) | `asylum_uvvm.jtag_bfm_pkg` | TAP, or chain of TAPs | `t_jtag_if` |
| [remote_bitbang](#remote_bitbang-rbb_bfm_pkg) | `asylum_uvvm.rbb_bfm_pkg` | JTAG master that decodes the bytes of OpenOCD | `t_rbb_if` |

A BFM drives the signals of its interface record, which the testbench connects to the DUT.

> [!IMPORTANT]
> Initialize the signal with `init_<name>_if_signals`, as in the example above. Without it, the BFM drives `'U'` on the fields that come from the DUT.

Call the procedures of one interface from a single process. A second process is a second driver: the signals go to `'X'`.

The procedures end with the optional parameters `scope`, `msg_id_panel` and `config`; pass them by name. `apb_check`, `jtag_check_dr` and `rbb_check_dr` compare with an expected value, where `'-'` is a don't care bit. A difference raises an alert of severity `alert_level`, an optional parameter placed before `scope` (default `error`).

### APB: `apb_bfm_pkg`

| Field of `t_apb_if` | Direction | Type | Description |
|---------------------|-----------|------|-------------|
| `psel`, `penable`, `pwrite` | to DUT | std_logic | Transfer control |
| `paddr` | to DUT | unsigned | Address, width set by the signal declaration |
| `pwdata` | to DUT | std_logic_vector | Write data, width set by the signal declaration |
| `prdata` | from DUT | std_logic_vector | Read data, width set by the signal declaration |
| `pready` | from DUT | std_logic | `'0'`: wait state |
| `pslverr` | from DUT | std_logic | Transfer error |

| Procedure | Parameters | Description |
|-----------|------------|-------------|
| `apb_write` | `addr_value, data_value, msg, clk, apb_if` | One write. Data narrower than `pwdata` is extended with zeros |
| `apb_read` | `addr_value, data_value, msg, clk, apb_if` | One read, returned in the variable `data_value`, of the same width as `prdata` |
| `apb_check` | `addr_value, data_exp, msg, clk, apb_if` | One read, compared with `data_exp` |

### JTAG: `jtag_bfm_pkg`

| Field of `t_jtag_if` | Direction | Type | Description |
|----------------------|-----------|------|-------------|
| `tck` | to DUT | std_logic | Test clock, generated by the BFM |
| `tms`, `tdi` | to DUT | std_logic | Mode and data to the TAP |
| `trst_b` | to DUT | std_logic | Test reset (TRST), active low, optional |
| `tdo` | from DUT | std_logic | Data from the TAP |

| Procedure | Parameters | TCK cycles | Description |
|-----------|------------|------------|-------------|
| `jtag_reset` | `msg, jtag_if` | 6 | TRST pulse if `trst_enable`, then 5 cycles with TMS = 1, then Run-Test/Idle |
| `jtag_trst` | `msg, jtag_if` | 0 | TRST low for one TCK period, then one period of recovery. The TAP is left in Test-Logic-Reset |
| `jtag_idle` | `num_cycles, msg, jtag_if` | `num_cycles` | Cycles in Run-Test/Idle |
| `jtag_write_ir` | `ir_value, msg, jtag_if` | `ir_width` + 6 | Instruction scan. Checks that the TAP captured `"01"` in its two LSB, as IEEE 1149.1 requires |
| `jtag_scan_dr` | `data_value, data_out, msg, jtag_if` | width + 5 | Data scan. The captured value is returned in the variable `data_out`, of the same width |
| `jtag_check_dr` | `data_value, data_exp, msg, jtag_if` | width + 5 | Data scan, captured value compared with `data_exp`, of the same width |
| `jtag_ir_capture_monitor` | `jtag_if, expected` | | Concurrent monitor: see [Capture-IR monitor](#capture-ir-monitor) |

A scan also takes `idle_cycles` cycles, and the bits of the other TAPs of a [chain](#chain-of-taps).

> [!IMPORTANT]
> Call `jtag_reset` first: every scan starts and ends in Run-Test/Idle. After `jtag_trst`, call `jtag_idle` with 1 cycle to go to Run-Test/Idle.

### remote_bitbang: `rbb_bfm_pkg`

The testbench plays OpenOCD in front of a JTAG master such as `jtag_bitbang` of [asylum-debug-jtag](https://github.com/deuskane/asylum-debug-jtag). The commands go out on an AXI-Stream, or as UART frames with `config.uart = true`.

| Field of `t_rbb_if` | Direction | Type | Description |
|---------------------|-----------|------|-------------|
| `tdata` | to DUT | std_logic_vector(7 downto 0) | Command byte |
| `tvalid` | to DUT | std_logic | Command byte valid |
| `tready` | from DUT | std_logic | Command byte taken |
| `tx` | to DUT | std_logic | UART line of the commands, idle high |

| Procedure | Parameters | Bytes | Description |
|-----------|------------|-------|-------------|
| `rbb_reset` | `msg, clk, rbb_if` | 13, or 15 with TRST | TRST pulse if `trst_enable`, then 5 cycles with TMS = 1, then Run-Test/Idle |
| `rbb_idle` | `num_cycles, msg, clk, rbb_if` | 2 per cycle + 1 | Cycles in Run-Test/Idle. With 0 cycles, it sends nothing |
| `rbb_write_ir` | `ir_value, msg, clk, rbb_if, answers` | 3 per bit + 14 | As `jtag_write_ir` |
| `rbb_scan_dr` | `data_value, data_out, msg, clk, rbb_if, answers` | 3 per bit + 12 | As `jtag_scan_dr`. `data_out` is `'X'` if answers are missing |
| `rbb_check_dr` | `data_value, data_exp, msg, clk, rbb_if, answers` | 3 per bit + 12 | As `jtag_check_dr` |
| `rbb_tms` | `tms, msg, clk, rbb_if` | 2 per bit + 1 | One TCK cycle per bit of `tms`, left bit first, then TCK low |
| `rbb_read` | `tdo, msg, clk, rbb_if, answers` | 1 | Reads TDO once |
| `rbb_command` | `cmd, msg, clk, rbb_if` | length of `cmd` | Sends the characters of the string `cmd`, without waiting for answers |
| `rbb_check_answers` | `msg, answers` | 0 | At the end of a test: one answer per read, no more, no less |
| `rbb_axis_monitor` | `clk, tdata, tvalid, tready, answers` | | Concurrent monitor of the answers on an AXI-Stream. Only `scope` is optional |
| `rbb_uart_monitor` | `rx, stop, answers` | | Concurrent monitor of the answers on a UART line, active while `stop = '0'`. `scope` and `config` are optional |

`rbb_reset` and the scans take one more optional parameter, `jtag_config`: the [configuration of the JTAG BFM](#configuration), for the instruction width and the chain. The bits of the other TAPs count in a scan, and each idle cycle adds 2 bytes. A scan has at most 1024 bits (`C_RBB_DEPTH`).

One monitor collects the answers of the DUT in the signal `answers`, which the procedures read:

```vhdl
library asylum_uvvm;
use     asylum_uvvm.jtag_bfm_pkg.all;
use     asylum_uvvm.rbb_bfm_pkg.all;

  signal rbb_if  : t_rbb_if      := init_rbb_if_signals;
  signal answers : t_rbb_answers := C_RBB_ANSWERS_INIT;

  -- In the architecture: commands to the DUT, answers from the DUT
  s_axis_tdata  <= rbb_if.tdata;
  s_axis_tvalid <= rbb_if.tvalid;
  rbb_if.tready <= s_axis_tready;
  m_axis_tready <= '1';                               -- not driven by the monitor
  rbb_axis_monitor(clk, m_axis_tdata, m_axis_tvalid, m_axis_tready, answers);

  -- In the sequencer process
  rbb_reset   ("Reset the TAP", clk, rbb_if);
  rbb_write_ir("00001", "IDCODE", clk, rbb_if, answers);
  rbb_check_dr(x"00000000", x"4A7C0E35", "Read IDCODE", clk, rbb_if, answers);
```

Through a UART, connect `rbb_if.tx` to the RX pin of the DUT and call `rbb_uart_monitor` on its TX pin, with the same `config`. Use at most one interface on an AXI-Stream and one on a UART in a simulation: the reads are counted per transport.

## Configuration

Each BFM has a configuration record and a constant with the default values.

> [!TIP]
> Start from the default constant and change the fields you need, instead of writing a full aggregate: your code still compiles when a field is added to the record. In a package, compute the configuration in the body (deferred constant).

`t_apb_bfm_config`, default `C_APB_BFM_CONFIG_DEFAULT`:

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `max_wait_cycles` | natural | `10` | Maximum number of wait states |
| `max_wait_cycles_severity` | t_alert_level | `failure` | Severity of the alert beyond `max_wait_cycles` |
| `expected_pslverr` | std_logic | `'0'` | `pslverr` expected at the end of the transfer |
| `pslverr_severity` | t_alert_level | `error` | Severity of the alert when `pslverr` differs |
| `match_strictness` | t_match_strictness | `MATCH_EXACT` | How `apb_check` compares the bits |
| `id_for_bfm` | t_msg_id | `ID_BFM` | Message ID of the logs |
| `id_for_bfm_wait` | t_msg_id | `ID_BFM_WAIT` | Message ID of the log of a wait state |

`t_jtag_bfm_config`, default `C_JTAG_BFM_CONFIG_DEFAULT`:

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `tck_period` | time | `100 ns` | Period of TCK. Not used by the `remote_bitbang` BFM |
| `ir_width` | positive | `5` | Width of the instruction register, at least 2 |
| `idle_cycles` | natural | `0` | Run-Test/Idle cycles added at the end of each scan |
| `trst_enable` | boolean | `true` | The DUT has TRST. `false`: `jtag_reset` uses TMS only, `jtag_trst` raises a `TB_ERROR` |
| `head_ir`, `tail_ir` | natural | `0` | Instruction bits of the other TAPs, TDO side and TDI side: see [Chain of TAPs](#chain-of-taps) |
| `head_dr`, `tail_dr` | natural | `0` | Number of other TAPs, TDO side and TDI side |
| `match_strictness` | t_match_strictness | `MATCH_EXACT` | How `jtag_check_dr` and `rbb_check_dr` compare the bits |
| `id_for_bfm` | t_msg_id | `ID_BFM` | Message ID of the logs of the JTAG BFM |

`t_rbb_bfm_config`, default `C_RBB_BFM_CONFIG_DEFAULT`:

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `uart` | boolean | `false` | `false`: commands on the AXI-Stream. `true`: UART frames on `rbb_if.tx` |
| `uart_config` | t_uart_bfm_config | 115200 baud, no parity | Frames of the commands and of the answers: configuration of the UVVM UART BFM |
| `timeout` | time | `1 ms` | Maximum wait for `tready`, and for the answers |
| `id_for_bfm` | t_msg_id | `ID_BFM` | Message ID of the logs |

## Resources

This library is for simulation only: it has no synthesis results.

## Theory of Operation

| File | Unit | Role |
|------|------|------|
| [bfm/apb_bfm_pkg.vhd](bfm/apb_bfm_pkg.vhd) | `apb_bfm_pkg` | APB BFM |
| [bfm/jtag_bfm_pkg.vhd](bfm/jtag_bfm_pkg.vhd) | `jtag_bfm_pkg` | JTAG BFM and Capture-IR monitor |
| [bfm/rbb_bfm_pkg.vhd](bfm/rbb_bfm_pkg.vhd) | `rbb_bfm_pkg` | `remote_bitbang` BFM and monitors of the answers |
| [openocd/](openocd) | `rbb_jtag`, `rbb_axis`, `rbb_pkg` | Co-simulation kit, a core of its own: see [OpenOCD co-simulation](#openocd-co-simulation) |

### APB transfer

![APB write with one wait state, then a read](doc/uvvm-apb-transfer.svg)

The BFM drives the bus on the falling edge of `clk` and samples it on the rising edge. A transfer takes 2 cycles, plus the wait states. Two calls in a row give back-to-back transfers. Between them, `psel` falls for a quarter of a period, never on a rising edge.

### JTAG scan

![JTAG DR scan of 4 bits](doc/uvvm-jtag-dr-scan.svg)

TMS and TDI change when TCK falls. TDO is sampled just before TCK rises. The vectors are shifted LSB first. TCK stops high at the end of a scan.

### Chain of TAPs

The BFM scans one TAP, the target. The **head** is the TAPs between the target and TDO, the **tail** is the TAPs between TDI and the target:

```
        tail (TDI side)                        head (TDO side)
TDI --> [ TAP ] --> [ TAP ] --> [ target ] --> [ TAP ] --> TDO
```

`head_ir` and `tail_ir` are the sums of their instruction widths, `head_dr` and `tail_dr` their numbers of TAPs. They have the meaning of `HIR`, `TIR`, `HDR` and `TDR` in an SVF file. The BFM adds these bits around the bits of the target:

- Instruction scan: ones, so the other TAPs go to BYPASS.
- Data scan: zeros, one bit per TAP in BYPASS. Only the bits of the target are returned or checked.

The resets and the idle cycles act on every TAP. Example, a chain of three TAPs with 5-bit instructions:

| Target | `head_ir` | `tail_ir` | `head_dr` | `tail_dr` |
|--------|----------:|----------:|----------:|----------:|
| First TAP (TDI side) | 10 | 0 | 2 | 0 |
| Middle TAP | 5 | 5 | 1 | 1 |
| Last TAP (TDO side) | 0 | 10 | 0 | 2 |

```vhdl
  variable v_config : t_jtag_bfm_config := C_JTAG_BFM_CONFIG_DEFAULT;

  -- Target: the middle TAP
  v_config.head_ir := 5;
  v_config.tail_ir := 5;
  v_config.head_dr := 1;
  v_config.tail_dr := 1;
  jtag_write_ir("00001", "IDCODE of the middle TAP", jtag_if, config => v_config);
  jtag_check_dr(x"00000000", x"10002001", "Read IDCODE", jtag_if, config => v_config);
```

### Capture-IR monitor

`jtag_write_ir` checks only the two LSB that the TAP captured. `jtag_ir_capture_monitor` checks the whole value, for every instruction scan of the simulation, whoever drives the bus. Call it once in the architecture, next to the DUT:

```vhdl
  jtag_ir_capture_monitor(jtag_if, "00001");
```

- `expected` is `"01"` by default, extended with zeros to `ir_width`.
- The check is made in Update-IR: one `=> OK` log per scan, or an alert of severity `error`.
- A scan shorter than `head_ir + ir_width` raises an alert. The bits beyond are ignored.
- In a chain, the monitor checks the target of its own `config`. To check every TAP, set `ir_width` to the sum of the widths and `head_ir` to 0, and give the values of all the TAPs in `expected`, TDO side in the LSB.

### Bytes of remote_bitbang

| Byte | Command | Function that builds it |
|------|---------|-------------------------|
| `'0'` to `'7'` | Write TCK, TMS, TDI: bits 2, 1, 0 | `rbb_write_cmd(tck, tms, tdi)` |
| `'R'` | Read TDO: the DUT answers `'0'` or `'1'` | |
| `'r'`, `'s'`, `'t'`, `'u'` | Assert nothing, SRST, TRST, both | `rbb_reset_cmd(trst, srst)`, `'1'` is asserted |
| `'B'`, `'b'` | LED on, LED off | `rbb_blink_cmd(led)` |

The functions return strings for `rbb_command`, for example `rbb_command(rbb_reset_cmd('1', '0') & rbb_blink_cmd('1'), "TRST, LED on", clk, rbb_if)`.

For each bit of a scan, the BFM sends TCK low with TMS and TDI, `'R'`, then TCK high, as OpenOCD does. On the AXI-Stream, it sends at most one byte per cycle, on the falling edge of `clk`.

The BFM counts the reads and the answers from the start of the simulation. A missing answer, an answer without a read, and an answer other than `'0'` or `'1'` raise an alert.

### OpenOCD co-simulation

The core `asylum:verification:openocd` connects a real OpenOCD to a GHDL testbench through a TCP socket. `rbb_jtag` drives the JTAG pins of a TAP. `rbb_axis` gives the bytes to a DUT that decodes them. [doc/openocd-cosimulation.md](doc/openocd-cosimulation.md) explains how to add such a simulation to your core.

## Registers

This library has no registers.

## Programmer's Guide

This library has no software. The Tcl scripts for OpenOCD are in the [co-simulation page](doc/openocd-cosimulation.md#openocd-script).

## Design Verification

Each BFM is tested against a model written for the testbench, without the RTL of another IP. The alerts of the BFMs are tested too: a missing alert fails the run.

[sim/apb/tb_apb.vhd](sim/apb/tb_apb.vhd) tests the APB BFM (`sim_apb_<name>`). The slave model has a memory, wait states and an address that answers `pslverr`. It also checks the protocol.

Scenarios of `tb_apb`:

| Scenario | Checks |
|----------|--------|
| `reset_values` | Reads of the memory after the reset, one address per address bit |
| `write_read` | Write then read, narrow data, don't care bits, alert of `apb_check` on a difference |
| `back_to_back` | 4 writes and 4 reads, 2 cycles per transfer |
| `wait_states` | 1, 3 and `max_wait_cycles` wait states: duration and data |
| `pslverr` | `pslverr` expected, not expected, and missing |
| `timeout` | One wait state too many raises the timeout alert; the next transfer is normal |

[sim/jtag/tb_jtag.vhd](sim/jtag/tb_jtag.vhd) tests the JTAG BFM against a TAP model. Monitors check that TMS and TDI change only while TCK is low, and the Capture-IR value of every scan. It runs with a 5-bit instruction register and a 40-bit data register (`sim_jtag_<name>`). `sim_jtag_ir8` runs the whole list with 8 bits, 7 bits and a faster TCK.

Scenarios of `tb_jtag`, one TAP:

| Scenario | Checks |
|----------|--------|
| `reset_trst` | `jtag_reset` with TRST: one pulse, IDCODE selected |
| `reset_tms` | `jtag_reset` without TRST: no pulse, IDCODE selected |
| `idcode` | IDCODE read, don't care bits, alert of `jtag_check_dr` on a difference |
| `bypass` | BYPASS and an unknown opcode: captured at 0, then a delay of one bit |
| `user_dr` | Data register written and read back, kept while IDCODE is selected |
| `idle` | Number of TCK cycles of each procedure, with and without `idle_cycles` |
| `trst` | `jtag_trst` resets the TAP without a TCK edge; `TB_ERROR` with `trst_enable = false` |
| `ir_capture` | Monitor: normal scans, TRST during a scan, a scan too long |
| `ir_capture_error` | Monitor: alert on a wrong value and on a scan too short |

Scenarios of `tb_jtag`, chain of three TAPs of different widths:

| Scenario | Checks |
|----------|--------|
| `chain_idcode` | IDCODE of the whole chain, then of each TAP with the others in BYPASS |
| `chain_bypass` | BYPASS of the whole chain, then of each TAP as the target |
| `chain_user_dr` | Data register of each TAP written and read back, then the whole chain in one scan |
| `chain_ir_capture` | Monitors of the whole chain and of one TAP; alert on a wrong `head_ir` |

[sim/rbb/tb_rbb.vhd](sim/rbb/tb_rbb.vhd) tests the `remote_bitbang` BFM (`sim_rbb_<name>`). A decoder model drives the same chain of three TAPs. Each scenario ends with `rbb_check_answers`.

Scenarios of `tb_rbb`:

| Scenario | Checks |
|----------|--------|
| `commands` | Every write, reset and LED command on the outputs of the decoder |
| `tms` | `rbb_tms`, `rbb_reset` with and without TRST, `rbb_idle`: state of the TAPs, number of bytes and TCK cycles |
| `read` | `rbb_read` with TDO not driven, then the IDCODE bit by bit |
| `idcode` | IDCODE of the whole chain, then of each TAP; delay of the chain in BYPASS |
| `user_dr` | Data register of each TAP, with `idle_cycles`, then the whole chain in one scan |
| `uart` | Commands and answers as UART frames |
| `errors` | Alerts: difference, missing answer, answer without a read, command not taken, wrong `head_ir` |

[sim/openocd/tb_openocd.vhd](sim/openocd/tb_openocd.vhd) tests the co-simulation kit. OpenOCD 0.12 runs [sim/openocd/tap.cfg](sim/openocd/tap.cfg) on the TAP model: IDCODE, data scans, TRST and SRST. `sim_openocd_pin` uses `rbb_jtag`, `sim_openocd_byte` uses `rbb_axis` and the decoder model. Both need `gcc` and `openocd`, which the asylum-env image has.

Not simulated: values of `match_strictness` other than the default, and the GDB step of the kit, which the co-simulations of [PicoSoC](https://github.com/deuskane/asylum-soc-picosoc) use. The testbenches were checked with mutants of the BFMs and of the kit: see [sim/README.md](sim/README.md). How to run the targets or a list of scenarios, and the CI: [verification flow](https://github.com/deuskane/asylum-project/blob/main/doc/verification.md).

## Dependencies and Related IPs

| Core | Repository | Purpose |
|------|------------|---------|
| `bitvis:verification:uvvm` | [UVVM](https://github.com/UVVM/UVVM) | `uvvm_util`, and the UART BFM for `rbb_bfm_pkg` |
| `asylum:utils:pkg` (>= 1.10.0) | [asylum-utils-pkg](https://github.com/deuskane/asylum-utils-pkg) | `string_pkg`, testbenches only |
| `asylum:verification:openocd` (>= 1.1.0) | This repository | Co-simulation kit, `sim_openocd_*` only |

Used by the testbenches of [JTAG](https://github.com/deuskane/asylum-debug-jtag), [regtool](https://github.com/deuskane/asylum-utils-generators), the [32-bit processor](https://github.com/deuskane/asylum-processor-WardRV) and [PicoSoC](https://github.com/deuskane/asylum-soc-picosoc). All the IPs: [asylum-project](https://github.com/deuskane/asylum-project).

## License

Apache License 2.0, see [LICENSE](LICENSE).
