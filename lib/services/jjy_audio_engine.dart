// lib/services/jjy_audio_engine.dart
class JJYAudioEngine {
  static String get htmlSource => """
    <!DOCTYPE html>
    <html>
    <head><title>Full JJY Protocol Engine</title></head>
    <body>
      <script>
        const JST_OFFSET_MS = 9 * 60 * 60 * 1000;
        let audioCtx = null;
        let oscillator = null;
        let gainNode = null;
        let mainLoop = null;
        let lastTickEpochSec = null;
        let timeOffsetMs = 0;

        function toJstDate(utcMillis) {
          return new Date(utcMillis + JST_OFFSET_MS);
        }

        function getDayOfYearUtc(jstDate) {
          const year = jstDate.getUTCFullYear();
          const startOfYear = Date.UTC(year, 0, 0);
          const currentDay = Date.UTC(year, jstDate.getUTCMonth(), jstDate.getUTCDate());
          return Math.floor((currentDay - startOfYear) / 86400000);
        }

        function generateJJYFrame(jstDate) {
          const frame = new Array(60).fill(0);
          const min = jstDate.getUTCMinutes();
          const min10 = Math.floor(min / 10);
          const min1 = min % 10;
          const hour = jstDate.getUTCHours();
          const hour10 = Math.floor(hour / 10);
          const hour1 = hour % 10;
          const doy = getDayOfYearUtc(jstDate);
          const doy100 = Math.floor(doy / 100);
          const doy10 = Math.floor((doy % 100) / 10);
          const doy1 = doy % 10;
          const year = jstDate.getUTCFullYear() % 100;
          const year10 = Math.floor(year / 10);
          const year1 = year % 10;
          const wday = jstDate.getUTCDay();

          frame[0] = 'M'; frame[9] = 'P1'; frame[19] = 'P2'; frame[29] = 'P3';
          frame[39] = 'P4'; frame[49] = 'P5'; frame[59] = 'P0';

          frame[1] = (min10 & 4) ? 1 : 0; frame[2] = (min10 & 2) ? 1 : 0; frame[3] = (min10 & 1) ? 1 : 0;
          frame[4] = 0;
          frame[5] = (min1 & 8) ? 1 : 0; frame[6] = (min1 & 4) ? 1 : 0; frame[7] = (min1 & 2) ? 1 : 0; frame[8] = (min1 & 1) ? 1 : 0;

          frame[12] = (hour10 & 2) ? 1 : 0; frame[13] = (hour10 & 1) ? 1 : 0;
          frame[14] = 0;
          frame[15] = (hour1 & 8) ? 1 : 0; frame[16] = (hour1 & 4) ? 1 : 0; frame[17] = (hour1 & 2) ? 1 : 0; frame[18] = (hour1 & 1) ? 1 : 0;

          frame[22] = (doy100 & 2) ? 1 : 0; frame[23] = (doy100 & 1) ? 1 : 0;
          frame[24] = 0;
          frame[25] = (doy10 & 8) ? 1 : 0; frame[26] = (doy10 & 4) ? 1 : 0; frame[27] = (doy10 & 2) ? 1 : 0; frame[28] = (doy10 & 1) ? 1 : 0;
          frame[30] = (doy1 & 8) ? 1 : 0; frame[31] = (doy1 & 4) ? 1 : 0; frame[32] = (doy1 & 2) ? 1 : 0; frame[33] = (doy1 & 1) ? 1 : 0;

          // PA1: even parity of hour BCD bits (12, 13, 15..18)
          frame[36] = (frame[12] + frame[13] + frame[15] + frame[16] + frame[17] + frame[18]) % 2;
          // PA2: even parity of minute BCD bits (1..3, 5..8)
          frame[37] = (frame[1] + frame[2] + frame[3] + frame[5] + frame[6] + frame[7] + frame[8]) % 2;

          frame[41] = (year10 & 8) ? 1 : 0; frame[42] = (year10 & 4) ? 1 : 0; frame[43] = (year10 & 2) ? 1 : 0; frame[44] = (year10 & 1) ? 1 : 0;
          frame[45] = (year1 & 8) ? 1 : 0; frame[46] = (year1 & 4) ? 1 : 0; frame[47] = (year1 & 2) ? 1 : 0; frame[48] = (year1 & 1) ? 1 : 0;
          frame[50] = (wday & 4) ? 1 : 0; frame[51] = (wday & 2) ? 1 : 0; frame[52] = (wday & 1) ? 1 : 0;

          return frame;
        }

        function updateTimeOffset(offsetMs) {
          timeOffsetMs = Number.isFinite(offsetMs) ? offsetMs : 0;
        }

        function startJJY(targetFreq, offsetMs = 0) {
          updateTimeOffset(offsetMs);
          if (audioCtx) return;
          audioCtx = new (window.AudioContext || window.webkitAudioContext)();
          if (audioCtx.state === 'suspended') {
            audioCtx.resume();
          }
          oscillator = audioCtx.createOscillator();
          gainNode = audioCtx.createGain();
          oscillator.type = 'square';
          oscillator.frequency.setValueAtTime(targetFreq === 40 ? 13333.33 : 20000.00, audioCtx.currentTime);
          gainNode.gain.setValueAtTime(0, audioCtx.currentTime);
          oscillator.connect(gainNode);
          gainNode.connect(audioCtx.destination);
          oscillator.start();

          function tick() {
            if (!audioCtx || !gainNode) return;
            const trueUtcMs = Date.now() + timeOffsetMs;
            const epochSec = Math.floor(trueUtcMs / 1000);
            const currentMsInSec = ((trueUtcMs % 1000) + 1000) % 1000;

            if (lastTickEpochSec !== null && epochSec <= lastTickEpochSec) {
              mainLoop = setTimeout(tick, 1000 - currentMsInSec);
              return;
            }
            lastTickEpochSec = epochSec;

            const jstNow = toJstDate(trueUtcMs);
            const sec = jstNow.getUTCSeconds();
            const frame = generateJJYFrame(jstNow);
            const currentBit = frame[sec];
            let highDuration = 800;
            let pulseType = "0";

            if (currentBit === 1) { highDuration = 500; pulseType = "1"; }
            else if (typeof currentBit === 'string') { highDuration = 200; pulseType = "M"; }

            if (window.JJYChannel) {
              window.JJYChannel.postMessage(JSON.stringify({
                "second": sec,
                "pulseType": pulseType,
                "fullFrame": frame
              }));
            }

            const t = audioCtx.currentTime;
            gainNode.gain.cancelScheduledValues(t);
            gainNode.gain.setValueAtTime(1.0, t);
            gainNode.gain.setValueAtTime(0.0, t + (highDuration / 1000.0));

            const afterMsInSec = ((Date.now() + timeOffsetMs) % 1000 + 1000) % 1000;
            mainLoop = setTimeout(tick, 1000 - afterMsInSec);
          }
          tick();
        }

        function stopJJY() {
          if (mainLoop) { clearTimeout(mainLoop); mainLoop = null; }
          lastTickEpochSec = null;
          if (gainNode && audioCtx) {
            gainNode.gain.cancelScheduledValues(audioCtx.currentTime);
            gainNode.gain.setValueAtTime(0.0, audioCtx.currentTime);
          }
          if (oscillator) { oscillator.stop(); oscillator.disconnect(); }
          if (audioCtx) audioCtx.close();
          audioCtx = null; oscillator = null; gainNode = null;
        }
      </script>
    </body>
    </html>
  """;
}