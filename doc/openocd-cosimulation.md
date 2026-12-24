# Co-simulation with OpenOCD

The core `asylum:verification:openocd` connects a real OpenOCD to a GHDL testbench. The JTAG logic
of your design is then checked by the debugger that will drive it on the board, with or without GDB.
The kit has no dependency. The testbench, the OpenOCD script and the GDB script stay in your core.

## Table of Contents

1. [How it works](#how-it-works)
2. [In the core file](#in-the-core-file)
3. [In the testbench](#in-the-testbench)
4. [OpenOCD script](#openocd-script)
5. [GDB script](#gdb-script)
6. [Hooks and environment](#hooks-and-environment)
7. [Limits and pitfalls](#limits-and-pitfalls)

## How it works

OpenOCD uses its `remote_bitbang` adapter: it sends one byte per change of the JTAG pins, or per read
of TDO, through a TCP socket. A small server in C receives them inside the simulation, which calls it
through the VHPIDIRECT interface of GHDL. The bytes are listed in the
[README](../README.md#bytes-of-remote_bitbang).

The kit has two modes, one per kind of DUT:

| Mode | DUT | Entity | What the entity does |
|------|-----|--------|----------------------|
| PIN | TAP, with JTAG pins | `rbb_jtag` | Decodes the bytes and drives TCK, TMS, TDI, TRST and SRST |
| BYTE | JTAG master that decodes the bytes itself, such as `jtag_bitbang` | `rbb_axis` | Gives the bytes on an AXI-Stream, sends the answers back |

| File | Role |
|------|------|
| [openocd/rbb_jtag.vhd](../openocd/rbb_jtag.vhd) | Entity of the PIN mode |
| [openocd/rbb_axis.vhd](../openocd/rbb_axis.vhd) | Entity of the BYTE mode |
| [openocd/rbb_pkg.vhd](../openocd/rbb_pkg.vhd) | VHDL declaration of the functions of the server |
| [openocd/rbb_server.c](../openocd/rbb_server.c) | TCP server, compiled as `librbb.so` |
| [openocd/cosim.sh](../openocd/cosim.sh) | Hooks of the FuseSoC target: compile the server, start OpenOCD and GDB, check the result |
| [openocd/check.tcl](../openocd/check.tcl) | Tcl procedures for an OpenOCD script that checks by itself |

The VHDL files are compiled into the library `asylum_uvvm`. The other files are copied to `rbb/` in
the work directory of the simulation.

## In the core file

Replace `<ip>` by the name of your IP:

```yaml
filesets:
  sim_openocd:
    files        :
      - sim/openocd/tb_<ip>_openocd.vhd
      - sim/openocd/<ip>.cfg : {file_type : user, copyto : openocd/<ip>.cfg}
    file_type    : vhdlSource-2008
    depend       :
      - asylum:verification:openocd

targets:
  sim_openocd:
    filesets        : [hdl, sim_openocd]      # hdl: the fileset of your RTL
    toplevel        : tb_<ip>_openocd
    default_tool    : ghdl
    hooks :
      pre_build : [cosim_build]
      pre_run   : [cosim_start]
      post_run  : [cosim_check]

scripts:
  cosim_build : {cmd : [bash, rbb/cosim.sh, build]}
  cosim_start : {cmd : [bash, rbb/cosim.sh, start, openocd/<ip>.cfg]}   # with GDB: add the GDB script
  cosim_check : {cmd : [bash, rbb/cosim.sh, check]}
```

## In the testbench

PIN mode:

```vhdl
  ins_rbb : entity asylum_uvvm.rbb_jtag
    generic map
    ( CLK_DIV         => 4
    )
    port map
    ( clk_i           => clk
     ,arst_b_i        => arst_b
     ,tck_o           => tck
     ,tms_o           => tms
     ,tdi_o           => tdi
     ,trst_b_o        => trst_b
     ,srst_b_o        => srst_b
     ,tdo_i           => tdo
     ,quit_o          => quit
    );
```

BYTE mode:

```vhdl
  ins_rbb : entity asylum_uvvm.rbb_axis
    port map
    ( clk_i           => clk
     ,arst_b_i        => arst_b
     ,m_axis_tdata_o  => cmd_tdata          -- bytes of OpenOCD
     ,m_axis_tvalid_o => cmd_tvalid
     ,m_axis_tready_i => cmd_tready
     ,s_axis_tdata_i  => ans_tdata          -- answers of the DUT
     ,s_axis_tvalid_i => ans_tvalid
     ,s_axis_tready_o => open               -- always '1'
     ,quit_o          => quit
    );
```

| Generic | Entity | Type | Default | Description |
|---------|--------|------|---------|-------------|
| `CLK_DIV` | `rbb_jtag` | positive | `1` | Minimum number of cycles of `clk_i` between two pin changes. The period of TCK is at least twice that |
| `TDO_X_SEVERITY` | both | severity_level | `failure` | Severity of the report when OpenOCD reads an unknown TDO |

- The entities start after the release of `arst_b_i`. The simulation then waits for OpenOCD, 120 s at
  most.
- `quit_o` rises when OpenOCD quits, is killed, or never came. End the simulation on it, and keep a
  time limit in the testbench. The simulation runs while OpenOCD works, so its simulated time changes
  from run to run: give a large limit.
- `'Z'` and `'H'` on TDO are read as 1, as with a pull-up. `'U'`, `'X'`, `'W'` and `'-'` are a bug of
  the DUT: they are reported, and sent as 1.

## OpenOCD script

Without GDB, the OpenOCD script makes the checks. [sim/openocd/tap.cfg](../sim/openocd/tap.cfg) is a
complete example. Start with the adapter:

```tcl
adapter driver remote_bitbang
remote_bitbang host 127.0.0.1
remote_bitbang port 9824
transport select jtag
```

On a board, replace these lines by those of your JTAG probe, and keep the rest. After `init`, load the
procedures of the kit:

```tcl
source rbb/check.tcl

irscan tb.tap 1
check "IDCODE" [drscan tb.tap 32 0] 0x5a7c3e1b

scenario_end
```

- `check <name> <got> <expected>` compares the result of a `drscan` with a value, and prints an `OK` or
  a `FAIL` line. Compare 64 bits at most: above, two different values can give `OK`. Read a longer
  register in several fields: `drscan tb.tap 64 0 8 0` returns a list, the low bits first.
- `scenario_end` prints `SCENARIO PASS` or `SCENARIO FAIL`, then stops OpenOCD.

## GDB script

With a second argument, `cosim.sh start openocd/<ip>.cfg openocd/<scenario>.py` waits for the GDB port
of OpenOCD, then runs `gdb-multiarch -nx -batch -x` with this script. The GDB script makes the checks
and prints `SCENARIO PASS`. At its end, the hook stops OpenOCD through its TCL port. The OpenOCD script
must open both ports.

## Hooks and environment

- `build` compiles the server into `librbb.so`.
- `start` waits in the background for the port of the simulation, then starts OpenOCD, and GDB.
- `check` prints the logs, and fails unless the last one has the line `SCENARIO PASS`. The last one is
  `gdb.log` with GDB, `openocd.log` without.

The testbench can write a file `cosim.cfg` with `VAR=value` lines, before the release of `arst_b_i`:
they are exported to OpenOCD and GDB.

Environment variables of the hooks and of the server:

| Variable | Default | Description |
|----------|---------|-------------|
| `RBB_PORT` | `9824` | TCP port of the server. The OpenOCD script must use the same |
| `GDB_PORT` | `3333` | GDB port of the OpenOCD script |
| `TCL_PORT` | `6666` | TCL port of the OpenOCD script |
| `COSIM_PASS` | `SCENARIO PASS` | Line that `check` looks for |
| `COSIM_TIMEOUT` | `1800` | Limit in seconds of each wait for a port, of OpenOCD and of GDB |

The hooks need `gcc`, `openocd`, and `gdb-multiarch` with Python for a GDB script. The asylum-env image
has them.

## Limits and pitfalls

- Two co-simulations on the same host need two values of `RBB_PORT`, and of the GDB, TCL and telnet
  ports of OpenOCD, which stops if a port is taken. Disable the ports that you do not use, for example
  `telnet_port disabled`. In the CI, each target has its own container.
- After a TRST, OpenOCD 0.12 assumes that every TAP is in BYPASS: a `drscan` without a new `irscan`
  stops it on an assertion. Always do an `irscan` after `adapter assert trst`.
