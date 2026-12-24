
#!/usr/bin/bash
# 测试用例描述：测试mpv的基本选项，包括 --start, --no-audio, --no-video, --fs, --sub-file, --playlist

# 测试框架固定行
source "${OET_PATH}/libs/locallibs/common_lib.sh"

# 测试前函数
function pre_test() {
    LOG_INFO "Start environmental preparation."
    # 安装待测试的软件包
    DNF_INSTALL "mpv"
    # 原实现 touch 四个空文件，mpv 必然报 "Failed to recognize file format"。
    # 这里生成一段 1 秒静音 WAV，并复制成 .mp4/.mp3：mpv 按内容探测格式，
    # 扩展名不影响解码；同时准备合法的 SRT 与 M3U。
    python3 - <<'PY'
import wave
w = wave.open("test_audio.mp3", "wb")
w.setnchannels(1)
w.setsampwidth(2)
w.setframerate(8000)
w.writeframes(b"\x00\x00" * 8000)
w.close()
PY
    CHECK_RESULT $? 0 0 "failed to generate test audio"
    cp -f ./test_audio.mp3 ./test_video.mp4
    printf '1\n00:00:00,000 --> 00:00:01,000\nmpv subtitle test\n' > ./test_subtitle.srt
    printf './test_audio.mp3\n' > ./test_playlist.m3u
    LOG_INFO "End of environmental preparation!"
}

# 测试函数
function run_test() {
    LOG_INFO "Start to run test."
    # 被测机没有显示/音频设备，统一用 null 输出，只验证参数被解析且播放结束
    # 返回 0；否则 --fs 之类会因 "Failed to initialize video" 假红。
    mpv --vo=null --ao=null --really-quiet --start=10 "./test_video.mp4"
    CHECK_RESULT $? 0 0 "failed to start at 10 seconds"
    
    # 测试 --no-audio 参数
    mpv --vo=null --ao=null --really-quiet --no-audio "./test_video.mp4"
    CHECK_RESULT $? 0 0 "failed to disable audio"
    
    # 测试 --no-video 参数
    mpv --vo=null --ao=null --really-quiet --no-video "./test_audio.mp3"
    CHECK_RESULT $? 0 0 "failed to disable video"
    
    # 测试 --fs 参数
    mpv --vo=null --ao=null --really-quiet --fs "./test_video.mp4"
    CHECK_RESULT $? 0 0 "failed to enable fullscreen"
    
    # 测试 --sub-file 参数
    mpv --vo=null --ao=null --really-quiet --sub-file="./test_subtitle.srt" "./test_video.mp4"
    CHECK_RESULT $? 0 0 "failed to specify subtitle file"
    
    # 测试 --playlist 参数
    mpv --vo=null --ao=null --really-quiet --playlist="./test_playlist.m3u"
    CHECK_RESULT $? 0 0 "failed to specify playlist file"
    
    LOG_INFO "End of the test."
}

# 测试后函数
function post_test() {
    LOG_INFO "start environment cleanup."
    # 测试后环境恢复
    DNF_REMOVE "mpv"
    rm -f "./test_video.mp4" "./test_audio.mp3" "./test_subtitle.srt" "./test_playlist.m3u"
    LOG_INFO "End of environment cleanup!"
}

# 测试框架固定行
main "$@"
