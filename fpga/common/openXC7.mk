# Aus openXC7/demo-projects übernommen (BSD-3-Clause, Copyright (c) 2022, Hans Baier).
# Siehe fpga/common/LICENSE.openXC7-demo-projects. Änderungen: CHIPDB-Standardpfad,
# Rückfallweg ohne fpga-as, automatische Toolchain-Suche.

OPENXC7_MK_DIR := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))

# Ergänzung für dieses Repo: Ist die Toolchain nicht per export.sh aktiviert,
# aber unter OPENXC7_PREFIX installiert (Standard von scripts/setup-openxc7.sh),
# stellt das Makefile die Umgebung selbst ein.
OPENXC7_PREFIX ?= /opt/openxc7
ifeq ($(NEXTPNR_XILINX_DIR),)
ifneq ($(wildcard $(OPENXC7_PREFIX)/bin/nextpnr-xilinx),)
NEXTPNR_XILINX_DIR := $(OPENXC7_PREFIX)
PRJXRAY_DB_DIR := $(OPENXC7_PREFIX)/share/nextpnr/prjxray-db
export PATH := $(OPENXC7_PREFIX)/venv/bin:$(OPENXC7_PREFIX)/bin:$(PATH)
endif
endif

ifeq ($(NEXTPNR_XILINX_DIR),)
$(error openXC7-Toolchain nicht gefunden. Erst ./scripts/setup-openxc7.sh ausführen \
  (installiert nach $(OPENXC7_PREFIX)) oder OPENXC7_PREFIX=/pfad/zur/toolchain setzen)
endif

PRJXRAY_DB_DIR ?= ${NEXTPNR_XILINX_DIR}/share/nextpnr/prjxray-db

# The engine's chip database generator and assembler.  Both are part of the
# openXC7/nextpnr toolchain; the archived nextpnr-xilinx line (0.9.x) has
# neither, and a prefix from it otherwise fails here with a bare `python3: can't
# open file` or `fpga-as: command not found`.
XILINX_GEN = ${NEXTPNR_XILINX_DIR}/share/nextpnr/himbaechel/uarch/xilinx/gen/xilinx_gen.py
BBASM = ${NEXTPNR_XILINX_DIR}/bin/bbasm

DBPART = $(shell echo ${PART} | sed -e 's/-[0-9]//g')
SPEEDGRADE = $(shell echo ${PART} | sed -e 's/.*\-\([0-9]\)/\1/g')

CHIPDB ?= $(OPENXC7_MK_DIR)/../../build/chipdb
ifeq ($(CHIPDB),)
CHIPDB = $(OPENXC7_MK_DIR)/../../build/chipdb
endif

TOP ?= ${PROJECT}
TOP_MODULE ?= ${TOP}
TOP_VERILOG ?= ${TOP}.v

PNR_DEBUG ?= # --verbose --debug

BOARD ?= UNKNOWN
JTAG_LINK ?= --board ${BOARD}

XDC ?= ${PROJECT}.xdc

# fpga-as writes its target through a shell redirection, so a failure part-way
# leaves a truncated .bit that is NEWER than its prerequisite. The next make then
# skips regenerating it, and a truncated bitstream flashes, reports done 1, and
# the board does nothing -- done 1 means configuration completed, not that the
# design works. A CI matrix that checks only "was a .bit produced" reports green
# on exactly this.
#
# .DELETE_ON_ERROR makes make remove a target whose recipe failed, so the next
# run rebuilds it instead of building on top of the wreckage. It covers .fasm,
# .json and .bit as well, at no cost when nothing fails.
.DELETE_ON_ERROR:

.PHONY: all
all: ${PROJECT}.bit

.PHONY: program
program: ${PROJECT}.bit
	openFPGALoader ${JTAG_LINK} --bitstream $<

${PROJECT}.json: ${TOP_VERILOG} ${ADDITIONAL_SOURCES}
	yosys -p "synth_xilinx -flatten -abc9 ${SYNTH_OPTS} -arch xc7 -top ${TOP_MODULE}; write_json ${PROJECT}.json" $< ${ADDITIONAL_SOURCES}

# The chip database only needs to be generated once
# that is why we don't clean it with make clean.
#
# The engine generates a database per DIE, not per part, so derive the die
# from PART with the same device class the parser uses -- including its
# aliases: xc7a35t is served by the xc7a50t database and xc7z007s by
# xc7z010's.  CI pre-builds the databases and points CHIPDB at that
# directory, so this rule never fires there; in a devshell CHIPDB is unset
# and the database is built here on first use.
${CHIPDB}/${DBPART}.bin:
	@test -f "${XILINX_GEN}" || { \
	    printf '%s\n' \
	        "error: ${XILINX_GEN} not found." \
	        "  NEXTPNR_XILINX_DIR is \"${NEXTPNR_XILINX_DIR}\"." \
	        "  openXC7.mk generates the chip database with the openXC7/nextpnr" \
	        "  engine. Source the toolchain's export.sh (for a source build:" \
	        "  'source /opt/openxc7/export.sh') or rebuild the prefix with the" \
	        "  current toolchain-installer; a nextpnr-xilinx 0.9.x prefix has" \
	        "  no xilinx_gen.py." >&2; \
	    exit 1; \
	}
	@test -d "${PRJXRAY_DB_DIR}/${FAMILY}" || { \
	    printf '%s\n' \
	        "error: ${PRJXRAY_DB_DIR}/${FAMILY} is not a directory." \
	        "  Source the toolchain's export.sh or set PRJXRAY_DB_DIR to the" \
	        "  prjxray database for the ${FAMILY} family." >&2; \
	    exit 1; \
	}
	@test -x "${BBASM}" || { \
	    printf '%s\n' \
	        "error: ${BBASM} not found or not executable." \
	        "  Source the toolchain's export.sh or rebuild the prefix with the" \
	        "  current toolchain-installer." >&2; \
	    exit 1; \
	}
	mkdir -p ${CHIPDB}
	DIE=$$(echo ${PART} | sed -E 's/^(xc7z007s|xc7z012s|xc7z014s|xc7[azks][0-9]+t?|xc7vx[0-9]+t?).*/\1/'); \
	if [ "$$DIE" = xc7a35t ]; then DIE=xc7a50t; fi; \
	if [ "$$DIE" = xc7z007s ]; then DIE=xc7z010; fi; \
	echo "generating chipdb for $$DIE (${PART})"; \
	python3 ${XILINX_GEN} --xray ${PRJXRAY_DB_DIR}/${FAMILY} --device $$DIE --bba ${DBPART}.bba
	${BBASM} -l ${DBPART}.bba ${CHIPDB}/${DBPART}.bin
	rm -f ${DBPART}.bba

${PROJECT}.fasm: ${PROJECT}.json ${CHIPDB}/${DBPART}.bin ${XDC}
	nextpnr-xilinx --chipdb ${CHIPDB}/${DBPART}.bin --xdc ${XDC} --json ${PROJECT}.json --fasm $@ ${PNR_ARGS} ${PNR_DEBUG}
	
# fpga-as assembles the FASM into the bitstream in one process, where
# fasm2frames and xc7frames2bit needed two plus the .frames file between them.
# Its frames match that pair's on the designs in this repo -- artix7, kintex7,
# spartan7 and zynq7, compared frame by frame through its --dump_frames_file,
# bar two words in each of two transceiver frames of
# litex-sata-alientek-davincipro -- and it is 9x to 120x faster doing it.
${PROJECT}.bit: ${PROJECT}.fasm
	@test -d "${PRJXRAY_DB_DIR}/${FAMILY}" || { \
	    printf '%s\n' \
	        "error: ${PRJXRAY_DB_DIR}/${FAMILY} is not a directory." \
	        "  Source the toolchain's export.sh or set PRJXRAY_DB_DIR to the" \
	        "  prjxray database for ${FAMILY}." >&2; \
	    exit 1; \
	}
	@# Ergänzung für dieses Repo: Ohne fpga-as (z. B. wenn dessen Bazel-Build
	@# scheitert) auf den klassischen Weg fasm2frames + xc7frames2bit ausweichen.
	if command -v fpga-as >/dev/null 2>&1; then \
	    fpga-as --prjxray_db_path=${PRJXRAY_DB_DIR}/${FAMILY} --part ${PART} $< > $@; \
	else \
	    echo "fpga-as nicht gefunden, nutze fasm2frames + xc7frames2bit"; \
	    fasm2frames --part ${PART} --db-root ${PRJXRAY_DB_DIR}/${FAMILY} $< > ${PROJECT}.frames && \
	    xc7frames2bit --part_file ${PRJXRAY_DB_DIR}/${FAMILY}/${PART}/part.yaml \
	        --part_name ${PART} --frm_file ${PROJECT}.frames --output_file $@; \
	fi

.PHONY: clean
clean:
	@rm -f *.bit
	@rm -f *.frames
	@rm -f *.fasm
	@rm -f *.json
	@rm -f *.bin

.PHONY: pnrclean
pnrclean:
	rm *.fasm *.frames *.bit
