# Mutation testing of the BFMs and of the co-simulation kit

The testbenches were checked by mutation: a small change of a BFM or of the kit (a mutant) must make
at least one scenario fail. Each scenario was run alone. Every mutant of the tables is killed.

## Table of Contents

1. [tb_apb](#tb_apb)
2. [tb_jtag, one TAP](#tb_jtag-one-tap)
3. [tb_jtag, chain](#tb_jtag-chain)
4. [tb_rbb](#tb_rbb)
5. [tb_openocd](#tb_openocd)

## tb_apb

| Mutant | Killed by |
|--------|-----------|
| `penable` never set; no setup phase; reads sent as writes | Every scenario |
| `pready` ignored; timeout one cycle early | `wait_states`, `timeout` |
| `pslverr` not checked | `pslverr` |
| `apb_check` that never fails | `write_read` |
| Slave model that does not flag an abandoned transfer | `timeout` |

## tb_jtag, one TAP

| Mutant | Killed by |
|--------|-----------|
| TDO sampled after TCK fell again; MSB first; wrong TMS on the path to Shift-DR (2 mutants); instruction one bit too short; TMS and TDI changed with the rising edge | Every scenario |
| Instruction one bit too long | `idcode`, `bypass`, `user_dr`, `idle`, `ir_capture_error` |
| No TRST pulse | `reset_trst`, `trst`, `ir_capture` |
| TRST never released | Every scenario but `reset_tms` |
| Reset with 2 cycles with TMS = 1 only | `reset_tms`, `idle` |
| `idle_cycles` ignored | `idle` |
| `jtag_check_dr` that never fails | `idcode` |
| `jtag_trst` with a TCK edge, with TMS = 0, or without `TB_ERROR` when `trst_enable` is `false` | `trst` |
| Monitor that never alerts, checks only the two LSB, or does not clear the captured value | `ir_capture_error` |
| Monitor that samples TDO in Capture-IR | Every scenario |
| Monitor that ignores TRST (2 mutants), or keeps the last bits of a long scan | `ir_capture` |

A TDO sampled just after the rising edge of TCK, instead of just before, changes nothing: a TAP changes
TDO on the falling edge. This mutant is equivalent.

## tb_jtag, chain

| Mutant | Killed by |
|--------|-----------|
| Head and tail swapped, instruction scan | Every `chain_*` scenario |
| Head and tail swapped, data scan | `chain_idcode`, `chain_user_dr` |
| Other TAPs filled with zeros in an instruction scan | `chain_idcode`, `chain_bypass`, `chain_user_dr` |
| Other TAPs filled with ones in a data scan | `chain_bypass` |
| Head or tail bits not shifted, instruction scan | Every `chain_*` scenario |
| Head bits not shifted, data scan | `chain_idcode`, `chain_user_dr` |
| Tail bits not shifted, data scan | `chain_user_dr` |
| Head bits left in the data read | `chain_idcode`, `chain_bypass`, `chain_user_dr` |
| Scan one bit short | Every scenario of `tb_jtag` |
| Monitor that ignores its place in the chain, or uses `tail_ir` | Every `chain_*` scenario |

## tb_rbb

| Mutant | Killed by |
|--------|-----------|
| `rbb_tms`: wrong TMS with TCK high; right bit first | Every scenario but `commands` |
| `rbb_tms`: TCK left high | `tms`, `read` |
| `rbb_reset` without the final TMS = 0 | Every scenario but `commands` |
| `rbb_reset` with 4 cycles with TMS = 1; SRST pulsed instead of TRST | `tms` |
| `rbb_write_cmd`: TCK and TDI swapped | Every scenario |
| `rbb_reset_cmd`: TRST and SRST swapped | `commands`, `tms` |
| `rbb_blink_cmd` inverted | `commands`, `uart` |
| Scan: last `'R'` lost; answers in the wrong order, or one bit off; last bit without TMS = 1; instruction scan through Select-DR only | `idcode`, `user_dr`, `uart`, `errors` |
| Scan: MSB first; head and tail swapped, instruction; other TAPs filled with zeros, instruction | `idcode`, `user_dr`, `uart` |
| Scan: head and tail swapped, data | `idcode`, `user_dr` |
| Scan: other TAPs filled with ones, data | `idcode` |
| `idle_cycles` ignored | `user_dr` |
| No wait for the answers | `read`, `uart` |
| `rbb_read` always `'1'` | `read`, `errors` |
| Missing answers not detected; answer without a read not detected; `rbb_check_dr` that never fails; Capture-IR not checked | `errors` |
| `tready` not waited | `idcode`, `user_dr`, `errors` |
| `tvalid` not cleared | `commands`, `tms` |
| AXI-Stream monitor that sees nothing | `read`, `idcode`, `user_dr`, `errors` |
| UART ignored; UART monitor that drops the answers | `uart` |

## tb_openocd

| Mutant | Killed by |
|--------|-----------|
| `rbb_tick` returns the byte; TDO not returned (`rbb_tick`, `rbb_jtag`); TRST not decoded; TRST and SRST swapped; `CLK_DIV` ignored; TCK and TDI swapped | `sim_openocd_pin` |
| `rbb_axis` calls `rbb_tick`; answers not returned; byte overwritten while `tready` is low | `sim_openocd_byte` |
| TAP model whose TRST does not reset the instruction; unknown TDO read by OpenOCD | Both |
