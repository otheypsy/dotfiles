# FFMPEG Commands

## Video Files

### Add soft subtitles to MP4

```pwsh
ffmpeg                              `
  -i "<<input_mp4_file>>"           `
  -i "<<input_srt_file>>"           `
  -c:v copy                         `
  -c:a copy                         `
  -c:s mov_text                     `
  -metadata:s:s:0 language=eng      `
  -metadata:s:s:0 title="English"   `
  "<<output_mp4_file>>"
```

### Concatenate multiple video files of same type

```pwsh
ffmpeg                `
  -f concat           `
  -safe 0             `
  -i "<<parts_txt>>"  `
  -c copy             `
  "<<output_file>>"
```

### Reduce video bitrate and copy audio

```pwsh
ffmpeg 
  -i "<<input_file>>"  `
  -b:v 1M              `
  -c:a copy            `   
  "<<output_file>>"
```

## Audio Files

### Resources

- https://trac.ffmpeg.org/wiki/Waveform
- https://github.com/readloud/ffmpeg-batch-script/blob/main/Complete%20FFmpeg%20Audio%20Visualization%20%26%20Video%20Processing%20Guide.md#stereo-visualizations

### Static Visualization

```pwsh
ffmpeg                          `
  -i "<<input_audio_file>>"     `
  -filter_complex showwavespic  `
  -frames:v 1                   `
  "<<output_png_file>>"
```

### Static Visualization - Customize Colors

```pwsh
$size="640x240"       `
$bg_col="#c0c0c0"     `
$peak_col="#3232c8"   `
$rms_col="#6464dc"    `
                      `
ffmpeg                                                                              `
  -i "<<input_audio_file>>"                                                         `
  -f lavfi                                                                          `
  -i "color=c=#c0c0c0:s=640x240"                                                    `
  -filter_complex                                                                   `
  "[0:a] showwavespic=s=640x240:split_channels=1:colors=#3232c8:filter=peak [pk];   `
  [0:a] showwavespic=s=640x240:split_channels=1:colors=#6464dc [rms],               `
  [pk] [rms] overlay=format=auto [nobg], [1:v] [nobg] overlay=format=auto"          `
  -frames:v 1 -update true                                                          `
  "<<output_png_file>>"
```
