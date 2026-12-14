#!/bin/bash
# success download with gsutil with pure link, already support normalize the name of video to replace the special character so gsutil can do that. The ID of movie is preserved. (a long time ago, the iqiyi has used manually upload so not encounter this issue)
# usage: bash run_download_gsutil_fromBatch_HelpedIntergrated.sh batch_files.csv_movie yt-dlp.conf_wetv FullMovies false

if [ "$#" -ne 4 ]; then
  echo "Usage: $0 <batch_file> <yt-dlp_config> <bucket_folder_under_emotionforlove> <use_name:true|false>" >&2
  exit 1
fi

batch_file=$1
yt_dlp_config=$2
bucket_folder=$3
use_name=$4

if [ "$use_name" != "true" ] && [ "$use_name" != "false" ]; then
  echo "use_name must be true or false" >&2
  exit 1
fi

#the xargs will transfer line by line to the previous command of it - in this case, it is export'
export "$( cat ~/.bashrc | grep -E "^[^ ]*='" | xargs)"
echo "$video_folder"
cd "$video_folder"
hihi=`pwd`
echo "Current directory: $hihi"

upload_to_gcs() {
  local display_name=$1
  local use_name=$2
  local name=$3
  local downloaded_path=$4
  local gsutil_log="gsutil-${BASHPID}.log"
  local -a upload_files=()

  if [ "$use_name" = "true" ]; then
    mapfile -d '' -t upload_files < <(
      find "$video_folder" -maxdepth 1 -type f -iname "$name.*" ! -iname '*.vtt' -print0
    )
  else
    upload_files=("$downloaded_path")
  fi

  if [ "${#upload_files[@]}" -eq 0 ]; then
    echo "$display_name: no video files found for upload" >> FAIL.log
    return 1
  fi

  if gsutil cp "${upload_files[@]}" "gs://$bucket_name/$bucket_folder" >"gsutilLog/$gsutil_log" 2>&1; then
    echo "$display_name:already on gcp bucket" >> SUCCESS.log
    rm -f -- "${upload_files[@]}"
  else
    echo "$display_name: gsutil upload failed; see $gsutil_log" >> FAIL.log
    return 1
  fi
}

upload_pids=()
while true; do
	# Your code to check the file and process it goes here
	if [ -s "$batch_file" ]; then
		echo "File is not empty"
		head -n 1 "$batch_file" >demo-multiple-process.txt
		sed -i '1,1d' "$batch_file"
		# cat demo-multiple-process.txt, only use 4, can 6 but the card is soon to be hot so auto turn off then it is not a choice.
		#      this still not output exactly 1080p            -f "bv[width=1920]+ba/b"

		batch_row=$(cat demo-multiple-process.txt)
		batch_row=${batch_row%$'\r'}
		if [ "$use_name" = "true" ]; then
		  IFS=',' read -r name url extra_fields <<< "$batch_row"
		  if [ -z "$name" ] || [ -z "$url" ] || [ -n "$extra_fields" ]; then
		    echo "Invalid batch row: expected exactly <name>,<url>, got: $batch_row" >&2
		    exit 1
		  fi
		  display_name=$name
		else
		  url=$batch_row
		  if [ -z "$url" ]; then
		    echo "Invalid batch row: URL cannot be empty" >&2
		    exit 1
		  fi
		  display_name=$url
		fi
		echo "Processing yt-dlp: $display_name"

		# yt-dlp processing here > a log file  (1)
		if [ "$use_name" = "true" ]; then
			yt-dlp --config-locations "$yt_dlp_config" --output "$video_folder/$name.%(ext)s" "$url" >>yt-dlp.log 2>&1
		else
			yt-dlp --config-locations "$yt_dlp_config" --print after_move:filepath "$url" >>yt-dlp.log 2>&1
		fi
		yt_dlp_exit_code=$?

		# check if the exit code is 0: yes, continue to the next step, no, then log and continue to next file.

		if [ $yt_dlp_exit_code -ne 0 ]; then
			echo "$display_name: Exit code exist and the file url get issue: $url" >> FAIL.log
			continue
		else
      srt_folder="$video_folder/srt"
      mkdir -p "$srt_folder"
# from above:  --print after_move:filepath , so, it will get the downloaded path correctly
      if [ "$use_name" = "false" ]; then
        downloaded_path=$(tail -n 1 yt-dlp.log)
        if [ -z "$downloaded_path" ] || [ ! -f "$downloaded_path" ]; then
          echo "Could not identify downloaded video: $url" >> FAIL.log
          continue
        fi

# normalize to avoid space or special char existing |||||||||||||||||||||||||||||||||
        downloaded_dir=$(dirname -- "$downloaded_path")
        downloaded_filename=$(basename -- "$downloaded_path")
        downloaded_extension=${downloaded_filename##*.}
        downloaded_stem=${downloaded_filename%.*}
        normalized_stem=$(printf '%s' "$downloaded_stem" | perl -CSD -Mutf8 -pe 's/[^\p{L}\p{N}]+/_/g; s/^_+|_+$//g')
        if [ -z "$normalized_stem" ]; then
          echo "Could not normalize downloaded video name: $downloaded_filename" >> FAIL.log
          continue
        fi
        normalized_path="$downloaded_dir/$normalized_stem.$downloaded_extension"
        if [ "$downloaded_path" != "$normalized_path" ]; then
          mv -- "$downloaded_path" "$normalized_path"
          downloaded_path=$normalized_path
        fi
# normalize to avoid space or special char existing |||||||||||||||||||||||||||||||||

		# /home/user/Videos/Title.mp4 -> video_name is Title
        video_name=$(basename "${downloaded_path%.*}")
        display_name=$video_name
      fi

      # if [ "$use_name" = "true" ]; then
      #   find "$video_folder" -maxdepth 1 -type f -iname "$name.*.vtt" -exec mv -t "$srt_folder" -- {} +
      # else  #the file-name contains space, special char, so can not use this manner.
      #   find "$video_folder" -maxdepth 1 -type f -iname "$video_name.*.vtt" -exec mv -t "$srt_folder" -- {} +
      # fi
      find "$video_folder" -maxdepth 1 -type f -iname "*.vtt" -exec mv -t "$srt_folder" -- {} +

      # Determine whether the downloaded media has video before checking its resolution.
      echo "The file is downloaded successfully. Checking its media streams."
      if [ "$use_name" = "true" ]; then
        stream_types=$(find "$video_folder" -maxdepth 1 -type f -iname "$name.*" ! -iname '*.vtt' -exec ffprobe -v error -show_entries stream=codec_type -of csv=p=0 {} \;)
      else
        stream_types=$(ffprobe -v error -show_entries stream=codec_type -of csv=p=0 "$downloaded_path")
      fi

      if ! printf '%s\n' "$stream_types" | grep -qx 'video' &&
         printf '%s\n' "$stream_types" | grep -qx 'audio'; then
        echo "Audio file detected; skipping resolution check."
        upload_to_gcs "$display_name" "$use_name" "${name-}" "${downloaded_path-}" &
        upload_pids+=("$!")
      else
        if [ "$use_name" = "true" ]; then
          find "$video_folder" -maxdepth 1 -type f -iname "$name.*" ! -iname '*.vtt' -exec ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of default=nw=1 {} \; &>ffprobe.log
        else
          ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of default=nw=1 "$downloaded_path" >ffprobe.log
        fi

        echo '---------**---------' >> RESOLUTION.log
        echo "$display_name" >> RESOLUTION.log
        cat ffprobe.log >> RESOLUTION.log
        echo '---------**---------' >> RESOLUTION.log

        width=$(grep "width=" ffprobe.log | awk -F'=' '{print $2}')
        if [ "$width" -ge 1900 ]; then
          echo "Resolution is greater than 1080p, continue to the next step."
          # ;if the file is enough resolution, then push to gcp bucket (1)  >

          upload_to_gcs "$display_name" "$use_name" "${name-}" "${downloaded_path-}" &
          upload_pids+=("$!")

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

        else
          echo "Resolution is not sufficient."

          current_retry=`grep -F -c "$display_name" RESOLUTION.log`
          if [ $current_retry -ge 2 ]; then
            echo "Failed after 2 tried" >> FAIL.log
            echo "$url" >> FAIL.log
          else
            cat demo-multiple-process.txt >> "$batch_file"  #handle again this file later
          fi

          if [ "$use_name" = "true" ]; then
            find "$video_folder" -maxdepth 1 -type f -iname "$name.*" ! -iname '*.vtt' -exec rm -f -- {} +
          else
            rm -f -- "$downloaded_path"
          fi
        

        fi
      fi
		fi

		

		# ------------
		# ;if the file is enough resolution, then gsutils cp to the bucket > a log file, and then delete the local file, and then continue to the next one. (2)

		# check if the 'Operation completed' is in the log file: no, continue to the next one, yes, then exit the code.
		# -------------

		


		echo "Is waiting for the next file to process..."
		sleep 20
	else
		echo "File is empty"
		break
	fi
done

for upload_pid in "${upload_pids[@]}"; do
  if ! wait "$upload_pid"; then
    echo "Upload process $upload_pid failed; inspect FAIL.log and its gsutil log." >&2
  fi
done
