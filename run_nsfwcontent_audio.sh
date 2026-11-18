#!/bin/bash
#the xargs will transfer line by line to the previous command of it - in this case, it is export'
export "$( cat ~/.bashrc | grep -E "^[^ ]*='" | xargs)"
echo "$video_folder"
cd "$video_folder"
hihi=`pwd`
echo "Current directory: $hihi"
while true; do
	# Your code to check the file and process it goes here
	if [ -s batch_files.csv_nsfw ]; then
		echo "File is not empty"
		head -n 1 batch_files.csv_nsfw >demo-multiple-process.txt
		sed -i '1,1d' batch_files.csv_nsfw
		# cat demo-multiple-process.txt, only use 4, can 6 but the card is soon to be hot so auto turn off then it is not a choice.
		#      this still not output exactly 1080p            -f "bv[width=1920]+ba/b"

		name=$(cat demo-multiple-process.txt | awk -F, '{print $1}')
		#name=`echo $name|trim`
		url=$(cat demo-multiple-process.txt | awk -F, '{print $2}')
		#url=`echo $url|trim`
		echo "Processing yt-dlp: $name with URL: $url"

		# yt-dlp processing here > a log file  (1)
		yt-dlp --downloader aria2c  --output "$video_folder/$name.%(ext)s" $url >yt-dlp.log 2>&1
		yt_dlp_exit_code=$?

		# check if the exit code is 0: yes, continue to the next step, no, then log and continue to next file.

		if [ $yt_dlp_exit_code -ne 0 ]; then
			echo "$name: Exit code exist and the file url get issue: $url" >> FAIL.log
			continue
		else
			# Handle success case here if needed
			:
		fi

		# ------------
		# ;if the file is enough resolution, then gsutils cp to the bucket > a log file, and then delete the local file, and then continue to the next one. (2)
		# -------------


		


		echo "Is waiting for the next file to process..."
		sleep 2
	else
		echo "File is empty"
		break
	fi
done
