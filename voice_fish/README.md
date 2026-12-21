# Fish Audio voices

The Mandarin lines of 主任, 旁白 and 無線電, and the 台語 lines of the residents, the bride and the
neighbour on the intercom, spoken by voices from the public library of
[Fish Audio](https://fish.audio) with `tools/fish_voices.py` (model s2.1-pro-free). The voice for
each speaker is under `"fish"` in `dialogue/lines.json`; each 台語 line has a voice of its own
there (ten Taiwanese voices: old men, an old woman, aunties, a young wife, the bride), moved a
little off the library voice by `"shift"` semitones. They are made on a machine with a Fish Audio
key and kept here, since the build machine has none; `tools/make_voices.py` copies them into `voice/`.
In the text sent to the voice, 都更 is written 督更 (read ㄉㄨ更) and 永泰街 is written 永泰接, so they
are read the Taiwan way; the subtitles are unchanged.
