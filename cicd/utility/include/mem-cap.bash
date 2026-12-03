#!/bin/bash

# shellcheck disable=2034  ## memCapArgs is read by whoever sources this.

##	Purpose:
##		The memory cap for the pipeline's containers and for its run on this
##		machine. Source it and call:
##			fMemCap                  Sets memCap and memCapArgs from CICD_MEM_CAP.
##			fMemCap_Scope <cmd>...   Runs <cmd> in a capped systemd user scope, once.
##		CICD_MEM_CAP is a docker size such as 24g, or none. The default is a third
##		of the RAM, 4g to 32g. A step killed at the cap exits 137.
##	History: At bottom.

##	Copyright © 2026 Jim Collier [ID: 2უNაɘ«҂թȹɤξπ๙¿ձϖ]
##	Licensed under The MIT License (MIT). Full text at:
##		https://mit-license.org/
##	SPDX-License-Identifier: MIT

## The cap, such as 24g, or empty for none.
declare memCap=""
## What every docker run takes for it.
declare -a memCapArgs=()

## A runaway step has to die alone, before the OOM killer reaches for the
## desktop. On 2026-11-08 another project's analyzer took 67 GB plus 18 GB of
## swap on b23, and the desktop session went first. So no swap, and the step
## is first in line. No zuid step needs more than the default: the peaks on b23
## to 2026-11-08 were the container run at 4.3 GB over 22 runs, page cache
## included, and every other step was small. Returns 1, with both empty, when
## CICD_MEM_CAP is neither a size nor none.
fMemCap(){
	local kb="" cap="${CICD_MEM_CAP:-}"
	memCap=""; memCapArgs=()
	if [[ "${cap}" == "none" ]]; then return 0; fi
	if [[ -z "${cap}" ]]; then
		kb="$(awk '/^MemTotal:/ { print $2 }' /proc/meminfo 2>/dev/null || true)"
		[[ "${kb}" =~ ^[0-9]{1,12}$ ]] || kb=0
		cap=$((kb / 3 / 1048576)); ((cap <= 32)) || cap=32; ((cap >= 4)) || cap=4
		cap+="g"
	fi
	## Matched, never read as arithmetic, so x[$(cmd)] can't run.
	[[ "${cap}" =~ ^[1-9][0-9]{0,14}[kmgKMG]?$ ]] || return 1
	memCap="$(tr 'KMG' 'kmg' <<< "${cap}")"
	memCapArgs=(--memory "${memCap}" --memory-swap "${memCap}" --oom-score-adj 1000)
}

## The command again, in a user scope with the cap and no swap, under choom
## 1000, then never returns. Containers are dockerd's children, not ours, so
## they take memCapArgs as well. Returns, to run as before, under no cap, a
## scope already, or no user systemd, as on a Mac, a BSD or a bare CI runner.
## OOMPolicy continue, so a step the kernel kills fails and cleanup still runs.
fMemCap_Scope(){  ## command...
	if [[ -z "${memCap}" || -n "${ZUID_MEM_SCOPE:-}" ]]; then return 0; fi
	command -v choom >/dev/null 2>&1 || return 0
	systemd-run --user --scope --quiet true >/dev/null 2>&1 || return 0
	export ZUID_MEM_SCOPE="${memCap}"
	exec systemd-run --user --scope --quiet -p "MemoryMax=$(tr 'kmg' 'KMG' <<< "${memCap}")" -p MemorySwapMax=0 -p OOMPolicy=continue \
		choom -n 1000 -- "$@"
}

##	History:
##		- 20261109 JC: Created. CICD_MEM_CAP, for the containers and the run.
