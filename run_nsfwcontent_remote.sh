#!/bin/bash

if [ "$#" -ne 3 ]; then
  echo "Usage: $0 <batch_file> <yt-dlp_config> <bucket_folder_under_emotionforlove>" >&2
  exit 1
fi

batch_file=$1
yt_dlp_config=$2
bucket_folder=$3

#the xargs will transfer line by line to the previous command of it - in this case, it is export'
export "$( cat ~/.bashrc | grep -E "^[^ ]*='" | xargs)"
echo "$video_folder"
cd "$video_folder"
hihi=`pwd`
echo "Current directory: $hihi"
while true; do
	# Your code to check the file and process it goes here
	if [ -s "$batch_file" ]; then
		echo "File is not empty"
		head -n 1 "$batch_file" >demo-multiple-process.txt
		sed -i '1,1d' "$batch_file"
		# cat demo-multiple-process.txt, only use 4, can 6 but the card is soon to be hot so auto turn off then it is not a choice.
		#      this still not output exactly 1080p            -f "bv[width=1920]+ba/b"

		name=$(cat demo-multiple-process.txt | awk -F, '{print $1}')
		#name=`echo $name|trim`
		url=$(cat demo-multiple-process.txt | awk -F, '{print $2}')
		#url=`echo $url|trim`
		echo "Processing yt-dlp: $name with URL: $url"

		# yt-dlp processing here > a log file  (1)
		yt-dlp --config-locations "$yt_dlp_config" --output "$video_folder/$name.%(ext)s" $url >yt-dlp.log 2>&1
		yt_dlp_exit_code=$?

		# check if the exit code is 0: yes, continue to the next step, no, then log and continue to next file.

		if [ $yt_dlp_exit_code -ne 0 ]; then
			echo "$name: Exit code exist and the file url get issue: $url" >> FAIL.log
			continue
		else
      srt_folder="$video_folder/srt"
      mkdir -p "$srt_folder"
      find "$video_folder" -maxdepth 1 -type f -iname "$name.*.vtt" -exec mv -t "$srt_folder" -- {} +

      # the next one: check the ffprobe of the file just download (because the file name and url still in this session variable) so if the file is not enough 1080p to 2k, then re - download with overwrite the file 
			echo "The file is downloaded successfully. check the ffprobe of the file just download."
      find "$video_folder" -maxdepth 1 -type f -iname "$name.*" -exec ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of default=nw=1 {} \; &>ffprobe.log

      echo '---------**---------' >> RESOLUTION.log
      echo $name >> RESOLUTION.log
      cat ffprobe.log >> RESOLUTION.log
      echo '---------**---------' >> RESOLUTION.log

      width=$(grep "width=" ffprobe.log | awk -F'=' '{print $2}')
      if [ "$width" -ge 1900 ]; then
        echo "Resolution is greater than 1080p, continue to the next step."
        # ;if the file is enough resolution, then push to gcp bucket (1)  >

        find "$video_folder" -maxdepth 1 -type f -iname "$name.*" ! -iname '*.vtt' -exec gsutil cp {} "gs://$bucket_name/$bucket_folder" \; &>gsutil.log 


        echo "$name:already on gcp bucket" >> SUCCESS.log

        # ;if the file is enough resolution, then push to youtube namthien (2) >

#        cd $upload_folder
#        bash run.sh $name
#        main_string=`tail -n 40 ./youtube.log`
#        sub_string="HTTP error"
#
#        if [[ "$main_string" == *"$sub_string"* ]]; then
#          echo "The daily limited reached"
#          exit
#        fi
#        echo "$name:already on youtube" >> SUCCESS.log

        find "$video_folder" -maxdepth 1 -type f -iname "$name.*" ! -iname '*.vtt' -exec rm -f -- {} +
        cd "$video_folder"


      else
        echo "Resolution is not sufficient."

        current_retry=`grep $name -c RESOLUTION.log`
        if [ $current_retry -ge 2 ]; then
          
          echo "$name: Failed after 2 retries" >> FAIL.log
        else
          cat demo-multiple-process.txt >> "$batch_file"  #handle again this file later
        fi

        find "$video_folder" -maxdepth 1 -type f -iname "$name.*" ! -iname '*.vtt' -exec rm -f -- {} +
        

      fi
		fi

		

		# ------------
		# ;if the file is enough resolution, then gsutils cp to the bucket > a log file, and then delete the local file, and then continue to the next one. (2)

		# check if the 'Operation completed' is in the log file: no, continue to the next one, yes, then exit the code.
		# -------------

		


		echo "Is waiting for the next file to process..."
		sleep 2
	else
		echo "File is empty"
		break
	fi
done
