#-----------------------------------------------------------------------------
# Title      : Checks of the OpenOCD scripts of the co-simulations
# Project    : Asylum
#-----------------------------------------------------------------------------
# File       : check.tcl
# Author     : mrosiere
#-----------------------------------------------------------------------------
# Description: Sourced by the .cfg of a co-simulation without GDB script
#              (source rbb/check.tcl, cwd = work root) :
#                check <name> <got> <exp> : compares the hex result of a
#                    drscan (<got>, without 0x) with <exp> (hex with 0x,
#                    any width, or decimal), prints "OK   : ..." or
#                    "FAIL : ..."
#                scenario_end             : prints "SCENARIO PASS" when
#                    every check passed, else "SCENARIO FAIL", then
#                    shutdown
#-----------------------------------------------------------------------------
# Copyright (c) 2026
#-----------------------------------------------------------------------------
# Revisions  :
# Date        Version  Author   Description
# 2026-11-24  1.0      mrosiere Created from tap.cfg of
#                               asylum-verification-uvvm and jtag.cfg of
#                               asylum-debug-jtag
# 2026-12-24  1.1      mrosiere check : hex digits compared, not numbers (two
#                               different values above 64 bits gave OK)
#-----------------------------------------------------------------------------

set fail 0

# Hex digits without the leading zeros, in lower case
proc hex_digits {value} {
    return [string trimleft [string tolower $value] 0]
}

# The digits are compared as text : a Tcl number has 64 bits only
proc check {name got exp} {
    global fail
    if {![string match "0x*" $exp]} {
        set exp [format 0x%x $exp]
    }
    if {[regexp {^[0-9a-fA-F]+$} $got] && [hex_digits $got] eq [hex_digits [string range $exp 2 end]]} {
        echo "OK   : $name : 0x$got"
    } else {
        echo "FAIL : $name : 0x$got instead of $exp"
        set fail 1
    }
}

proc scenario_end {} {
    global fail
    if {$fail} {
        echo "SCENARIO FAIL"
    } else {
        echo "SCENARIO PASS"
    }
    shutdown
}
