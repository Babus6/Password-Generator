#!/bin/bash

set -euo pipefail

ERROR_MESSAGE='Run as "./script.sh [--demo] LENGTH", where length is a number in range [8,32].'
DEMO=0
length=12

parse_args() {
	local parsed=0
	while [[ "$#" -gt 0 && "$1" == --* ]]; do
		case "$1" in
			--demo)
				if [[ DEMO -eq 0 ]]; then
					DEMO=1
					((++parsed))
					shift
				else
					echo "$ERROR_MESSAGE">&2
					exit 2
				fi
			;;	
			--help)
		
				if [[ "$#" -eq 1 && $parsed -eq 0 ]]; then
					print_help
					exit 0
				else
					echo "$ERROR_MESSAGE">&2
					exit 2
				fi
			;;
			*)
				echo "Unknown option: $1">&2
				exit 2
			;;
		esac
	done
	if [[ $# -gt 1 ]]; then
		echo "$ERROR_MESSAGE">&2
		exit 2
	fi
	if [[ "$#" -eq 1 ]]; then	#if no argument is left, then length has its default value 12
		
		if [[ ! "$1" =~ ^[0-9]+$ ]]; then	#check that given parameter is integer
			echo "$ERROR_MESSAGE">&2
			exit 2
		fi
		if [[ "$1" -lt 8 || "$1" -gt 32 ]]; then	#length must be in range [8,32]
			echo "$ERROR_MESSAGE">&2
			exit 2
		fi
		length="$1"
	fi
}

populate_pool () {
	for x in {65..90} #capital letters
	do
		char=$(printf "\\$(printf '%03o' $x)") #from integer to octal to character e.g: 97==>octal 141==> \\141, which gives 'a'
		pool+=("$char")		#use parentheses to append every character as a different element. Otherwise, it will all be a single string	
	done

	for x in {97..122} #small letters
	do
		char=$(printf "\\$(printf '%03o' $x)")
		pool+=("$char")
	done

	for x in {48..57} #numbers
	do
		char=$(printf "\\$(printf '%03o' $x)")
		pool+=("$char")
	done

	for x in {33..47} #all the loops below populate the table with the rest of the printable ascii characters
	do
		char=$(printf "\\$(printf '%03o' $x)")
		pool+=("$char")
	done

	
	for x in {58..64}
	do
		char=$(printf "\\$(printf '%03o' $x)")
		pool+=("$char")
	done
	
	for x in {91..96}
	do
		char=$(printf "\\$(printf '%03o' $x)")
		pool+=("$char")
	done
	
	for x in {123..126}
	do
		char=$(printf "\\$(printf '%03o' $x)")
		pool+=("$char")
	done
}

print_pool() {
	echo "Pool size is $pool_size"
	echo "Printing pool..."
	for x in "${pool[@]}"
	do
		echo -n "$x"
	done
	echo " "
}

print_password() {
	echo -n "Password is:"

	for x in "${password[@]}"
	do
		echo -n "$x"
	done
	echo ""
}

find_limit() {		#Implement unbiased choice of map positions (for more info: cat README)
	remainder=$((256%pool_size))
	limit=$((256-remainder))
	echo "$limit"
}

map_byte () {	#Integer --> Character in pool
	local begin="$1"
	local end="$2"
	local size=$((end-begin+1))
	position=$(( (byte%size) + begin ))
	password+=("${pool[$position]}")
}

force_place () {	#read 4 bytes from dev/urandom. Each byte is mapped to a specific range of the pool
	counter=0
	while read -r byte; do
	case "$counter" in
	0)				#A-Z range
		begin=0
		end=25
	;;
	1)				#a-z range
		begin=26
		end=51
	;;
	2)				#0-9 range
		begin=52
		end=61
	;;
	3)				#symbols range
		begin=62
		end=$pool_size
	;;
	esac
	map_byte  $begin $end
	((++counter))
	done < <(head -c 4 /dev/urandom | od -tu1 -w1 -An -v)
	
}

shuffle_password() {	#Fisher-Yates algorithm to finalize password
	for (( i=$pool_size-1; i>0; i-- )); do
    		j=$(( RANDOM % (i+1) ))
    		tmp="${password[i]}"
    		password[i]="${password[j]}"
    		password[j]="$tmp"
	done
}

calculate_entropy() {
	local log=$(echo "l($pool_size)" | bc -l)
	echo "$log*$length" | bc -l
}

print_help() {
	cat README
}
################################## main script starts here ##############################################################
#########################################################################################################################

parse_args "$@"
bytes_to_read=$((length-4)) #4 bytes will be force-placed

password=()
pool=()
position=0
populate_pool
pool_size="${#pool[@]}"
byte_limit=$(find_limit)
entropy=$(calculate_entropy)
force_place

if ((DEMO==1)); then
	print_pool
	echo "Password length is $length"
	echo "Every byte greater or equal to $byte_limit will be rejected"
	echo "entropy is $entropy"
	echo "First 4 characters force-placed:"
	print_password
fi


while [[ "$bytes_to_read" -gt 0 ]]; do					#read bytes from dev/urandom - format them as one unsigned integer/line
	if ((DEMO==1)); then								#read lines until the desired number of valid bytes is read
		echo "I have to read $bytes_to_read bytes"
	fi
	bytes_read=0
	while read -r byte; do	#newline character is not included in read
		if ((byte < byte_limit)); then
			bytes_read=$((bytes_read + 1))	
			map_byte 0 $((pool_size-1))
			if ((DEMO==1)); then
				echo "[APPROVED]: $byte -->$position -->${pool[$position]}"
			fi
		else
			if ((DEMO==1)); then
				echo "[Rejected]: $byte">&2
			fi
		fi
	done < <(head -c "$bytes_to_read" /dev/urandom | od -tu1 -w1 -An -v)
	if ((DEMO==1)); then
		echo "Successfully read $bytes_read in this turn..."
		echo "----------------------------------------------------------------"
	fi
	bytes_to_read="$((bytes_to_read-bytes_read))"
done
if ((DEMO==1)); then
	echo "Before Scramble:"
	print_password
fi

#shuffle_password

formatted_password=()		#format password as a string so it can get copied in clipboard
for x in "${password[@]}"
do
	formatted_password+="$x"
done

if ((DEMO==1)); then
	echo "After Scramble:"
fi

echo "Password Successfully generated!"
echo "$formatted_password"



echo -n "$formatted_password" | wl-copy > /dev/null 2>&1 #try to copy to clipboard using wl-copy
if [[ "$?" -ne 0 ]]; then
	echo -n "$formatted_password" | xclip -sel clip > /dev/null 2>&1 #if failed, try to copy with xclip
fi

if [[ "$?" -eq 0 ]]; then
	echo "Copied to clipboard"
else
	echo "Unable to copy to clipboard! Try installing wl-clipboard or xlcip" >&2
	echo "PLEASE COPY AND PASTE YOUR PASSWORD SOMEWHERE SAFE SINCE IT WAS NOT COPIED TO CLIPBOARD">&2
fi
