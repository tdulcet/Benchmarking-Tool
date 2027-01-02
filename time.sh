#!/bin/bash

# Copyright © Teal Dulcet
# Benchmarking tool
# Adapted from hyperfine: https://github.com/sharkdp/hyperfine
# Run: ./time.sh [OPTIONS] <command(s)>...

# set -e
set -o pipefail

# Set the variables below

# Number of warmup runs before the actual benchmark
WARMUP=0
# Minimum number of runs for each command
MINRUNS=''
# Maximum number of runs for each command
MAXRUNS=''
# Exact number of runs for each command
RUNS=''

# Command(s)
COMMANDS=(

)
# Command name(s)
NAMES=(

)

# Setup command to execute before all runs for each command
SETUP=''
# Prepare command(s) to execute before each run
PREPARE=(

)
# Conclude command(s) to execute after each run
CONCLUDE=(

)
# Cleanup command to execute after all runs for each command
CLEANUP=''

# Ignore-failure
# FAILURE=1

# Export CSV
# CSV=table.csv
# Export JSON
# JSON=table.json

# bar_length=40

# Use Unicode characters in output
UNICODE=1
# Use color in output
COLOR=1
# Interactive output
INTERACTIVE=1
# Output where (null, pipe, inherit, <FILE>)
OUTPUT=null

# Default minimum number of runs
MIN=10
# Minimum benchmarking time (seconds)
MINTIME=3
# Threshold for warning about fast execution time (seconds)
MINEXECUTIONTIME=0.005
# Minimum modified Z-score for a datapoint to be an outlier
OUTLIERTHRESHOLD=14.826 # 1.4826 * 10.0

# Do not change anything below this

# Check if on Linux
if [[ $OSTYPE != linux* ]]; then
	echo "Error: This script must be run on Linux." >&2
	exit 1
fi

# Output usage
# usage <programname>
usage() {
	echo "Usage:  $1 [OPTION(S)] <command(s)>...
or:     $1 <OPTION>
All the options can also be set by opening the script in an editor and setting the variables at the top. See examples below.

Options:
    -w <NUM>        Warmup
                        Perform NUM warmup runs before the actual benchmark. This can be used to fill (disk) caches for I/O-heavy programs. Default: $WARMUP
    -m <NUM>        Min-runs
                        Perform at least NUM runs for each command. Default: ${MINRUNS:-$MIN}
    -M <NUM>        Max-runs
                        Perform at most NUM runs for each command. Default: ${MAXRUNS:-no limit}
    -r <NUM>        Runs
                        Perform exactly NUM runs for each command. If this option is not specified, it will automatically determines the number of runs.
    -s <command>    Setup
                        Execute command before each set of runs. This is useful for compiling your software with the provided parameters, or to do any other work that should happen once before a series of benchmark runs, not every time as would happen with the prepare option.
    -p <command>    Prepare
                        Execute command before each run. This is useful for clearing disk caches, for example. The prepare option can be specified once for all commands or multiple times, once for each command. In the latter case, each preparation command will be run prior to the corresponding benchmark command.
    -f <command>    Conclude
                        Execute command after each timing run. This is useful for killing long-running processes started (e.g. a web server started in prepare), for example. The conclude option can be specified once for all commands or multiple times, once for each command. In the latter case, each conclude command will be run after the corresponding benchmark command.
    -c <command>    Cleanup
                        Execute command after the completion of all benchmarking runs for each individual command to be benchmarked. This is useful if the commands to be benchmarked produce artifacts that need to be cleaned up.
    -i              Ignore-failure
                        Ignore non-zero exit codes of the benchmarked programs.
    -u              ASCII
                        Do not use Unicode characters in output.
    -N              No color
                        Do not use color in output.
    -S              Disable interactive
                        Disable interactive output and progress bars.
    -C <FILE>       Export CSV
                        Export the timing summary statistics as CSV to the given FILE.
    -j <FILE>       Export JSON
                        Export the timing summary statistics and timings of individual runs as JSON to the given FILE.
    -o <WHERE>      Output	
                        Control where the output of the benchmark is redirected. <WHERE> can be:
                            null: Redirect both stdout and stderr to '/dev/null' (default).
                            pipe: Feed stdout through a pipe before discarding it and redirect stderr to '/dev/null'.
                            inherit: Output the stdout and stderr.
                            <FILE>: Write both stdout and stderr to the given FILE.
    -n <NAME>       Command-name
                        Give a meaningful name to a command. This can be specified multiple times if several commands are benchmarked.
    -h              Display this help and exit
    -v              Output version information and exit

Examples:
    Basic benchmark
    $ $1 'sleep 0.3'

    Benchmark two commands
    $ $1 'find -iname \"*.jpg\"' 'fd -e jpg -uu'

    Benchmark piped commands
    $ $1 'seq 0 10000000 | factor' 'seq 0 10000000 | uu-factor'

    Warmup runs
    $ $1 -w 3 'grep -R TODO *'

    Parameterized benchmark
    $ $1 -p 'make clean' 'make -j '{1..12}
    This performs benchmarks for 'make -j 1', 'make -j 2', … 'make -j 12'.

    Parameterized benchmark with step size
    $ $1 'sleep 0.'{3..7..2}
    This performs benchmarks for 'sleep 0.3', 'sleep 0.5' and 'sleep 0.7'.

    Parameterized benchmark with list
    $ $1 {gcc,clang}' -O3 main.c'
    This performs benchmarks for 'gcc -O3 main.c' and 'clang -O3 main.c'.
" >&2
}

if [[ $# -eq 0 ]]; then
	usage "$0"
	exit 1
fi

if [[ -n $NO_COLOR ]]; then
	COLOR=''
fi

while getopts "c:f:hij:m:n:o:p:r:s:uvw:C:SM:N" c; do
	case ${c} in
		c)
			CLEANUP=$OPTARG
			;;
		f)
			CONCLUDE+=("$OPTARG")
			;;
		h)
			usage "$0"
			exit 0
			;;
		i)
			FAILURE=1
			;;
		j)
			JSON=$OPTARG
			;;
		m)
			MINRUNS=$OPTARG
			;;
		n)
			NAMES+=("$OPTARG")
			;;
		o)
			OUTPUT=$OPTARG
			;;
		p)
			PREPARE+=("$OPTARG")
			;;
		r)
			RUNS=$OPTARG
			;;
		s)
			SETUP=$OPTARG
			;;
		u)
			UNICODE=''
			;;
		v)
			echo -e "Bash Benchmark 1.0\n"
			exit 0
			;;
		w)
			WARMUP=$OPTARG
			;;
		C)
			CSV=$OPTARG
			;;
		S)
			INTERACTIVE=''
			;;
		M)
			MAXRUNS=$OPTARG
			;;
		N)
			COLOR=''
			;;
		\?)
			echo -e "Try '$0 -h' for more information.\n" >&2
			exit 1
			;;
	esac
done
shift $((OPTIND - 1))

if [[ $# -eq 0 ]]; then
	usage "$0"
	exit 1
fi

if [[ -n $FORCE_COLOR ]]; then
	COLOR=1
fi

if [[ -n $COLOR ]]; then
	RED='\e[31m'
	GREEN='\e[32m'
	YELLOW='\e[33m'
	BLUE='\e[34m'
	MAGENTA='\e[35m'
	CYAN='\e[36m'
	BOLD='\e[1m'
	DIM='\e[2m'
	RESET_ALL='\e[m'
fi

decimal_point=$(locale decimal_point)

COMMANDS+=("$@")

if [[ -n $INTERACTIVE ]]; then
	if ! [[ -t 1 ]]; then
		INTERACTIVE=''
	fi
fi

# error <message>
error() {
	printf "${RED}Error${RESET_ALL}: %s\n" "$1" >&2
	exit 1
}

# warning <message>
warning() {
	printf "${YELLOW}Warning${RESET_ALL}: %s\n\n" "$1"
}

BLOCKS=("" "▏" "▎" "▍" "▌" "▋" "▊" "▉")

# Progress bar
# Adapted from: https://github.com/dylanaraps/pure-bash-bible#progress-bars
# bar <progress percentage (0-100)> [label] [color]
bar() {
	local text length label abar_length usage prog total
	WIDTH=${COLUMNS:-$(tput cols)}
	if [[ -n $COLOR ]]; then
		# https://stackoverflow.com/a/30938702
		text=$(echo "${2}" | sed 's/'$'\x1B''\[\([0-9]\+\(;[0-9]\+\)*\)\?m//g')
	else
		text=$2
	fi
	length=$((33 + ${#2} - ${#text}))

	printf '\e]9;4;1;%.0f\e\\' "${1/./$decimal_point}"

	if [[ -z $UNICODE ]]; then
		label="$(printf "%.1f" "${1/./$decimal_point}")%"
		abar_length=${bar_length:-$((WIDTH < 43 ? 10 : WIDTH - 36))}
		# usage=$(($1 * abar_length / 100))
		usage=$(echo "$1 $abar_length" | awk '{ printf "%d", $1 * $2 / 100 }')

		# Create the bar with spaces.
		if [[ ${#label} -gt $((abar_length - usage)) ]]; then
			printf -v prog "%$((abar_length - ${#label}))s"
			total=''
		else
			printf -v prog "%${usage}s"
			printf -v total "%$((abar_length - usage - ${#label}))s"
		fi

		output="${prog// /|}${total}${label}"
		printf "\e[K%-*s [${3}%s${3:+${RESET_ALL}}%s]\r" "$length" "${2}" "${output::usage}" "${output:usage}"
	else
		label="$(printf "%5.1f" "${1/./$decimal_point}")%"
		abar_length=${bar_length:-$((WIDTH < 50 ? 10 : WIDTH - 43))}
		((abar_length *= 8))
		usage=$(echo "$1 $abar_length" | awk '{ printf "%d", $1 * $2 / 100 }')

		# Create the bar with spaces.
		printf -v prog "%$((usage / 8))s"
		printf -v total "%$(((abar_length - usage) / 8))s"

		printf "\e[K%-*s %s [${3}${prog// /█}${BLOCKS[usage % 8]}${3:+${RESET_ALL}}${total}]\r" "$length" "${2}" "${label}"
	fi
}

# Calculate mean/average, standard deviation, median, min and max
# calc <times>...
calc() {
	# printf '%s\n' "$@" | awk 'NR==1 { max=min=$1 } { if ($1>max) max=$1; if ($1<min) min=$1; sum+=$1; sumsq+=$1^2 } END { printf "%.15g\t%.15g\t%.15g\t%.15g\n", sum/NR, sqrt(sumsq/NR-(sum/NR)^2), min, max }'
	printf '%s\n' "$@" | sort -n | awk '{ arr[NR]=$1; sum+=$1; sumsq+=$1^2 } END { mean=sum/NR; variance=sumsq/NR-mean^2; printf "%.15g\t%.15g\t%.15g\t%.15g\t%.15g\n", mean, sqrt(variance<0 ? 0 : variance), (NR%2==1) ? arr[(NR+1)/2] : (arr[NR/2]+arr[NR/2+1])/2, arr[1], arr[NR] }'
}

# Calculate mean/average
# mean <times>...
mean() {
	printf '%s\n' "$@" | awk '{ sum+=$1 } END { printf "%.15g\n", sum/NR }'
}

# Calculate speed, standard deviation and percentage
# ratio_stddev <mean> <standard deviation> <fastest mean> <fastest standard deviation>
ratio_stddev() {
	echo "$1 $2 $3 $4" | awk '{ mean=$1/$3; printf "%.15g\t%.15g\t%.15g\n", mean, mean * sqrt(($2/$1)^2+($4/$3)^2), (mean * 100) - 100 }'
}

# Calculate median
# median <times>...
median() {
	printf '%s\n' "$@" | sort -n | awk '{ arr[NR]=$1 } END { printf "%.15g\n", (NR%2==1) ? arr[(NR+1)/2] : (arr[NR/2]+arr[NR/2+1])/2 }'
}

# Calculate modified Z-scores
# Adapted from: https://github.com/sharkdp/hyperfine/blob/master/src/hyperfine/outlier_detection.rs
# modified_zscores <times>...
modified_zscores() {
	local x_median deviations mad

	x_median=$(median "$@")
	deviations=($(printf '%s\n' "$@" | awk 'function abs(x) { return x<0 ? -x : x } { printf "%.15g\n", abs($1 - '"$x_median"') }'))
	mad=$(median "${deviations[@]}")
	printf '%s\n' "$@" | awk -v x_median="$x_median" -v mad="$mad" 'BEGIN { max_dec = 0 } {
		vals[NR] = $1
		if (mad == 0 && index($1, ".") > 0) {
			s = $1
			sub(/^[^.]*\./, "", s)
			if (length(s) > max_dec) max_dec = length(s)
		}
	} END {
		if (mad == 0) {
			mad = (10 ^ -max_dec) / 4
			if (mad == 0) mad = 10 ^ -308
		}
		for (i = 1; i <= NR; ++i) {
			printf "%.15g\n", (vals[i] - x_median) / mad
		}
	}'
}

# Run command
# run <commands>...
run() {
	case ${OUTPUT} in
		null)
			eval -- "$*" <&- &>/dev/null
			;;
		pipe)
			eval -- "$*" <&- 2>/dev/null | cat >/dev/null
			;;
		inherit)
			eval -- "$*" <&- 1>&3- 2>&4-
			;;
		*)
			eval -- "$*" <&- &>>"$OUTPUT"
			;;
	esac
}

# Run preparation command
# prepare <commands index>
prepare() {
	if ((${#PREPARE[*]})); then
		{ run "${PREPARE[${#PREPARE[*]} > 1 ? $1 : 0]}"; } 3>&1 4>&2
		E=$?
		if ((E)); then
			if [[ -n $INTERACTIVE ]]; then
				printf '\e]9;4;2;\e\\\e[K'
			fi
			error "The preparation command terminated with a non-zero exit code $E. Append ' || true' to the command if you are sure that this can be ignored."
		fi
	fi
}

# Run conclusion command
# conclude <commands index>
conclude() {
	if ((${#CONCLUDE[*]})); then
		{ run "${CONCLUDE[${#CONCLUDE[*]} > 1 ? $1 : 0]}"; } 3>&1 4>&2
		E=$?
		if ((E)); then
			if [[ -n $INTERACTIVE ]]; then
				printf '\e]9;4;2;\e\\\e[K'
			fi
			error "The conclusion command terminated with a non-zero exit code $E. Append ' || true' to the command if you are sure that this can be ignored."
		fi
	fi
}

# Run command
# bench <commands index> <iteration>
bench() {
	local array

	prepare "$i"

	{ output=$(
		TIMEFORMAT='%6R %6U %6S'
		{ time run "${COMMANDS[$1]}"; } 2>&1
	); } 3>&1 4>&2
	E=$?
	if ((E)); then
		if [[ -z $FAILURE ]]; then
			if [[ -n $INTERACTIVE ]]; then
				printf '\e]9;4;2;\e\\\e[K'
			fi
			error "Command terminated with non-zero exit code $E in benchmark iteration $2. Use the '-i' ignore-failure option if you want to ignore this. Alternatively, use the '-o' output option to debug what went wrong. Output: $(echo "$output" | head -n -1)"
		fi
		((++ERRORS))
	fi

	array=($output)
	ELAPSED+=("${array[0]}")
	USER+=("${array[1]}")
	SYSTEM+=("${array[2]}")
	EXIT_CODES+=("$E")

	conclude "$i"
}

# cleanup
cleanup() {
	if [[ -n $JSON ]]; then
		echo '
  ]
}' >>"$JSON"
	fi
}

RE='^[0-9]+$'
if ! [[ $WARMUP =~ $RE ]]; then
	echo "Usage: Warmup must be a number" >&2
	exit 1
fi

if [[ ${#PREPARE[*]} -gt 1 && ${#COMMANDS[*]} -ne ${#PREPARE[*]} ]]; then
	echo "Error: The prepare option has to be provided just once or N times, where N is the number of benchmark commands." >&2
	exit 1
fi

if [[ ${#CONCLUDE[*]} -gt 1 && ${#COMMANDS[*]} -ne ${#CONCLUDE[*]} ]]; then
	echo "Error: The conclude option has to be provided just once or N times, where N is the number of benchmark commands." >&2
	exit 1
fi

if [[ ${#NAMES[*]} -gt ${#COMMANDS[*]} ]]; then
	echo "Error: Too many command-name options: expected ${#COMMANDS[*]} at most." >&2
	exit 1
fi

NAMES+=("${COMMANDS[@]:${#NAMES[*]}}")

if [[ -n $MINRUNS && ! $MINRUNS =~ $RE ]]; then
	echo "Usage: The minimum number of runs must be a number" >&2
	exit 1
fi
if [[ -n $MAXRUNS && ! $MAXRUNS =~ $RE ]]; then
	echo "Usage: The maximum number of runs must be a number" >&2
	exit 1
fi

if [[ -n $RUNS ]]; then
	if ! [[ $RUNS =~ $RE ]]; then
		echo "Usage: The number of runs must be a number" >&2
		exit 1
	fi

	MINRUNS=$RUNS
	MAXRUNS=$RUNS
fi

if [[ -n $MINRUNS && $MINRUNS -lt 2 ]] || [[ -n $MAXRUNS && $MAXRUNS -lt 2 ]]; then
	echo "Error: Number of runs below two." >&2
	exit 1
fi

if [[ -n $MAXRUNS ]]; then
	if [[ -z $MINRUNS && $MAXRUNS -lt $MIN ]]; then
		MINRUNS=$MAXRUNS
	fi

	if [[ -n $MINRUNS && $MINRUNS -gt $MAXRUNS ]]; then
		echo "Error: The minimum number of runs must be greater then or equal to the maximum number of runs." >&2
		exit 1
	fi
fi

MINRUNS=${MINRUNS:-$MIN}

if [[ -n $CSV ]]; then
	if [[ $CSV == - ]]; then
		CSV=/dev/stdout
	elif [[ -e $CSV ]]; then
		echo "Error: File '$CSV' already exists." >&2
		exit 1
	fi
fi
if [[ -n $JSON ]]; then
	if [[ $JSON == - ]]; then
		JSON=/dev/stdout
	elif [[ -e $JSON ]]; then
		echo "Error: File '$JSON' already exists." >&2
		exit 1
	fi
fi

trap 'cleanup' EXIT
if [[ -n $CSV ]]; then
	# echo 'command,mean,stddev,median,user,system,min,max' > "$CSV"
	echo 'Command,Mean (s),Std Dev (s),Median (s),Mean User (s),Mean System (s),Min (s),Max (s)' >"$CSV"
fi
if [[ -n $JSON ]]; then
	echo -n '{
  "results": [' >"$JSON"
fi

case ${OUTPUT} in
	null) ;;

	pipe) ;;

	inherit)
		INTERACTIVE=''
		;;
	*)
		if [[ -e $OUTPUT ]]; then
			echo "Error: File '$OUTPUT' already exists." >&2
			exit 1
		fi
		;;
esac

MEAN=()
STDDIV=()

for i in "${!COMMANDS[@]}"; do
	# Elapsed (wall clock) times
	ELAPSED=()
	# User times
	USER=()
	# System times
	SYSTEM=()
	EXIT_CODES=()

	ERRORS=0

	RUNS=$MINRUNS

	printf "${BOLD}Benchmark #%'d${RESET_ALL}: %s\n" $((i + 1)) "${NAMES[i]}"

	if [[ -n $SETUP ]]; then
		{ run "$SETUP"; } 3>&1 4>&2
		E=$?
		if ((E)); then
			error "The setup command terminated with a non-zero exit code $E. Append ' || true' to the command if you are sure that this can be ignored."
		fi
	fi

	if [[ $WARMUP -gt 0 ]]; then
		if [[ -n $INTERACTIVE ]]; then
			bar 0 "Performing warmup runs"

			percentages=($(for ((j = 0; j <= WARMUP; ++j)); do echo "$j"; done | awk '{ printf "%.15g\n", $1 / '"$WARMUP"' * 100 }'))
		fi

		for ((j = 0; j < WARMUP; ++j)); do
			prepare "$i"

			{ run "${COMMANDS[i]}"; } 3>&1 4>&2
			E=$?
			if ((E)) && [[ -z $FAILURE ]]; then
				if [[ -n $INTERACTIVE ]]; then
					printf '\e]9;4;2;\e\\\e[K'
				fi
				error "Command terminated with non-zero exit code $E in warmup iteration $j. Use the '-i' ignore-failure option if you want to ignore this."
			fi

			((k = j + 1))
			if [[ -n $INTERACTIVE ]] && [[ $WARMUP -le 20 || $((k % (WARMUP / MIN))) -eq 0 || $k -eq $WARMUP ]]; then
				bar "${percentages[k]}" "$(printf "Performing warmup run %'d/%'d" "$k" "$WARMUP")"
			fi

			conclude "$i"
		done
	fi

	if [[ -n $INTERACTIVE ]]; then
		bar 0 "Initial time measurement"
	fi

	bench "$i" 0

	# Keep the minimum run count if the first measurement is below timer resolution.
	runs=$(echo "$MINTIME ${ELAPSED[0]}" | awk '{ printf "%d", ($2 > 0 ? $1 / $2 : 0) }')

	if [[ $runs -gt $MINRUNS ]]; then
		if [[ -n $MAXRUNS && $runs -gt $MAXRUNS ]]; then
			RUNS=$MAXRUNS
		else
			RUNS=$runs
		fi
	fi

	if [[ -n $INTERACTIVE ]]; then
		percentages=($(for ((j = 0; j <= RUNS; ++j)); do echo "$j"; done | awk '{ printf "%.15g\n", $1 / '"$RUNS"' * 100 }'))
		bar "${percentages[1]}" "$(printf "Run %'d/%'d, estimate: ${GREEN}%'.3fs${RESET_ALL}" 1 "$RUNS" "${ELAPSED[0]/./$decimal_point}")"
	fi

	for ((j = 1; j < RUNS; ++j)); do
		bench "$i" "$j"

		((k = j + 1))
		if [[ -n $INTERACTIVE ]] && [[ $RUNS -le 20 || $((k % (RUNS / MIN))) -eq 0 || $k -eq $RUNS ]]; then
			amean=$(mean "${ELAPSED[@]}")
			bar "${percentages[k]}" "$(printf "Run %'d/%'d, estimate: ${GREEN}%'.3fs${RESET_ALL}" "$k" "$RUNS" "${amean/./$decimal_point}")"
		fi
		# echo "${ELAPSED[j]}"
	done

	if [[ -n $INTERACTIVE ]]; then
		printf '\e]9;4;0;\e\\\e[K'
	fi

	if [[ -n $CLEANUP ]]; then
		{ run "$CLEANUP"; } 3>&1 4>&2
		E=$?
		if ((E)); then
			error "The cleanup command terminated with a non-zero exit code $E. Append ' || true' to the command if you are sure that this can be ignored."
		fi
	fi

	array=($(calc "${ELAPSED[@]}"))
	amean=${array[0]}
	MEAN+=("$amean")
	stddiv=${array[1]}
	STDDIV+=("$stddiv")
	amedian=${array[2]}
	min=${array[3]}
	max=${array[4]}

	usermean=$(mean "${USER[@]}")
	systemmean=$(mean "${SYSTEM[@]}")

	# CPU used
	if [[ $amean == 0 ]]; then
		cpu=N/A
	else
		cpu=$(echo "$amean $usermean $systemmean" | awk '{ printf "%.15g\n", ($2 + $3) / $1 * 100 }')
		printf -v cpu "%'.1f%%" "${cpu/./$decimal_point}"
	fi

	if [[ -z $UNICODE ]]; then
		printf "  Time (${GREEN}${BOLD}mean${RESET_ALL} +- ${GREEN}${DIM}std dev${RESET_ALL}):          ${GREEN}${BOLD}%'7.4fs${RESET_ALL} +- ${GREEN}${DIM}%'7.4fs${RESET_ALL}             [User: ${BLUE}%'.4fs${RESET_ALL}, System: ${BLUE}%'.4fs${RESET_ALL}]\n" "${amean/./$decimal_point}" "${stddiv/./$decimal_point}" "${usermean/./$decimal_point}" "${systemmean/./$decimal_point}"
		printf "  Range (${CYAN}min${RESET_ALL} ... ${GREEN}median${RESET_ALL} ... ${MAGENTA}max${RESET_ALL}):  ${CYAN}%'6.3fs${RESET_ALL} ... ${GREEN}%'6.3fs${RESET_ALL} ... ${MAGENTA}%'6.3fs${RESET_ALL}   CPU: %6s, ${DIM}%'d runs${RESET_ALL}\n" "${min/./$decimal_point}" "${amedian/./$decimal_point}" "${max/./$decimal_point}" "$cpu" "$RUNS"
	else
		printf "  Time (${GREEN}${BOLD}mean${RESET_ALL} ± ${GREEN}${DIM}σ std dev${RESET_ALL}):     ${GREEN}${BOLD}%'7.4fs${RESET_ALL} ± ${GREEN}${DIM}%'7.4fs${RESET_ALL}          [User: ${BLUE}%'.4fs${RESET_ALL}, System: ${BLUE}%'.4fs${RESET_ALL}]\n" "${amean/./$decimal_point}" "${stddiv/./$decimal_point}" "${usermean/./$decimal_point}" "${systemmean/./$decimal_point}"
		printf "  Range (${CYAN}min${RESET_ALL} … ${GREEN}median${RESET_ALL} … ${MAGENTA}max${RESET_ALL}):  ${CYAN}%'6.3fs${RESET_ALL} … ${GREEN}%'6.3fs${RESET_ALL} … ${MAGENTA}%'6.3fs${RESET_ALL}   CPU: %6s, ${DIM}%'d runs${RESET_ALL}\n" "${min/./$decimal_point}" "${amedian/./$decimal_point}" "${max/./$decimal_point}" "$cpu" "$RUNS"
	fi

	if [[ -n $CSV ]]; then
		printf '%s,%s,%s,%s,%s,%s,%s,%s\n' "${NAMES[i]}" "$amean" "$stddiv" "$amedian" "$usermean" "$systemmean" "$min" "$max" >>"$CSV"
	fi
	if [[ -n $JSON ]]; then
		{
			if ((i)); then
				printf ','
			fi
			printf '
    {
      "command": "%s",
      "mean": %s,
      "stddev": %s,
      "median": %s,
      "user": %s,
      "system": %s,
      "min": %s,
      "max": %s,
      "times": [\n' "${NAMES[i]}" "$amean" "$stddiv" "$amedian" "$usermean" "$systemmean" "$min" "$max"
			printf '        %s,\n' "${ELAPSED[@]::${#ELAPSED[*]}-1}"
			printf '        %s
      ],
      "exit_codes": [\n' "${ELAPSED[@]: -1}"
			printf '        %s,\n' "${EXIT_CODES[@]::${#EXIT_CODES[*]}-1}"
			printf '        %s
      ]
    }' "${EXIT_CODES[@]: -1}"
		} >>"$JSON"
	fi

	echo

	if ((output = $(printf '%s\n' "${ELAPSED[@]}" | awk '$1<'"$MINEXECUTIONTIME"' { ++t } END { printf "%d", t }'))); then
		warning "$output run(s) of this command took less than $MINEXECUTIONTIME seconds to complete. Results might be inaccurate."
	fi

	if [[ $ERRORS -gt 0 ]]; then
		warning "Ignoring $ERRORS non-zero exit code(s)."
	fi

	scores=($(modified_zscores "${ELAPSED[@]}"))
	if (($(echo "${scores[0]} $OUTLIERTHRESHOLD" | awk '{ print ($1>$2) }'))); then
		text="The first benchmarking run for this command was significantly slower than the rest (${ELAPSED[0]}s). This could be caused by (filesystem) caches that were not filled until after the first run. "
		if [[ $WARMUP -gt 0 ]] && ((${#PREPARE[*]})); then
			text+="You are already using both the warmup option as well as the prepare option. Consider re-running the benchmark on a quiet system. Maybe it was a random outlier. Alternatively, consider increasing the warmup count."
		elif [[ $WARMUP -gt 0 ]]; then
			text+="You are already using the warmup option which helps to fill these caches before the actual benchmark. You can either try to increase the warmup count further or re-run this benchmark on a quiet system in case it was a random outlier. Alternatively, consider using the prepare option to clear the caches before each timing run."
		elif ((${#PREPARE[*]})); then
			text+="You are already using the prepare option which can be used to clear caches. If you did not use a cache-clearing command with prepare, you can either try that or consider using the warmup option to fill those caches before the actual benchmark."
		else
			text+="You should consider using the warmup option to fill those caches before the actual benchmark. Alternatively, use the prepare option to clear the caches before each timing run."
		fi
		warning "$text"
	elif ((output = $(printf '%s\n' "${scores[@]}" | awk 'function abs(x) { return x<0 ? -x : x } abs($1)>'"$OUTLIERTHRESHOLD"' { ++t } END { printf "%d", t }'))); then
		text="$output statistical outlier(s) were detected (> $OUTLIERTHRESHOLD modified Z-scores or about 10${UNICODE:+σ} std devs). Consider re-running this benchmark on a quiet system without any interferences from other programs."
		if [[ $WARMUP -eq 0 && ${#PREPARE[*]} -eq 0 ]]; then
			text+=" It might help to use the warmup or prepare options."
		fi
		warning "$text"
	fi
	# printf '%s\n' "${scores[@]}"
done

if [[ ${#MEAN[*]} -gt 1 ]]; then
	MIN=${MEAN[0]}
	fastest=0
	for i in "${!MEAN[@]}"; do
		if (($(echo "${MEAN[i]} $MIN" | awk '{ print ($1<$2) }'))); then
			MIN=${MEAN[i]}
			fastest=$i
		fi
	done

	echo -e "${BOLD}Summary${RESET_ALL}"
	if [[ $MIN == 0 ]]; then
		echo "  Cannot compare speeds because at least one command's mean execution time is below the timer's resolution."
		exit 0
	fi

	if [[ -z $UNICODE ]]; then
		printf "  #%'d '${CYAN}%s${RESET_ALL}' ran\n" $((fastest + 1)) "${NAMES[fastest]}"
	else
		printf "  #%'d ‘${CYAN}%s${RESET_ALL}’ ran\n" $((fastest + 1)) "${NAMES[fastest]}"
	fi

	for i in "${!MEAN[@]}"; do
		if [[ $i -ne $fastest ]]; then
			array=($(ratio_stddev "${MEAN[i]}" "${STDDIV[i]}" "${MEAN[fastest]}" "${STDDIV[fastest]}"))

			if [[ -z $UNICODE ]]; then
				printf "${GREEN}${BOLD}%'9.3f${RESET_ALL} +- ${GREEN}%'.3f${RESET_ALL} times (%'.1f%%) faster than #%'d '${MAGENTA}%s${RESET_ALL}'\n" "${array[0]/./$decimal_point}" "${array[1]/./$decimal_point}" "${array[2]/./$decimal_point}" $((i + 1)) "${NAMES[i]}"
			else
				printf "${GREEN}${BOLD}%'9.3f${RESET_ALL} ± ${GREEN}%'.3f${RESET_ALL} times (%'.1f%%) faster than #%'d ‘${MAGENTA}%s${RESET_ALL}’\n" "${array[0]/./$decimal_point}" "${array[1]/./$decimal_point}" "${array[2]/./$decimal_point}" $((i + 1)) "${NAMES[i]}"
			fi
		fi
	done
fi
