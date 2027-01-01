use std::fs::{self, File};
use std::io::{BufReader, BufWriter, Read, Seek, SeekFrom, Write};
use std::path::Path;

use anyhow::{Context, Result, anyhow, bail, ensure};

/// Возвращает `true`, если файл начинается с MP4-бокса `ftyp`.
pub fn is_mp4_file(path: &Path) -> Result<bool> {
    let mut f = File::open(path)?;
    let mut header = [0u8; 8];
    if f.read_exact(&mut header).is_err() {
        return Ok(false);
    }
    Ok(&header[4..8] == b"ftyp")
}

/// Извлекает сырой поток FLAC из контейнера `flac-mp4` (ISO BMFF) без перекодирования.
pub fn remux_flac_mp4(src: &Path, dst: &Path) -> Result<()> {
    let mut input =
        File::open(src).with_context(|| format!("не удалось открыть {}", src.display()))?;
    let file_len = input.metadata()?.len();

    let moov = read_top_level_box(&mut input, file_len, b"moov")?
        .ok_or_else(|| anyhow!("в MP4-файле отсутствует бокс moov"))?;

    let track = parse_flac_track(&moov)?;

    let out_file =
        File::create(dst).with_context(|| format!("не удалось создать {}", dst.display()))?;
    let mut writer = BufWriter::with_capacity(256 * 1024, out_file);
    writer.write_all(b"fLaC")?;
    writer.write_all(&track.dfla_metadata_blocks)?;

    let mut reader = BufReader::with_capacity(256 * 1024, input);
    let mut cur_pos = u64::MAX;
    let mut buf = Vec::new();

    for (offset, size) in track.samples {
        ensure!(
            offset
                .checked_add(size as u64)
                .is_some_and(|end| end <= file_len),
            "сэмпл FLAC выходит за пределы MP4-файла"
        );
        if cur_pos != offset {
            reader.seek(SeekFrom::Start(offset))?;
            cur_pos = offset;
        }
        buf.resize(size as usize, 0);
        reader.read_exact(&mut buf)?;
        writer.write_all(&buf)?;
        cur_pos += size as u64;
    }

    writer.flush()?;
    Ok(())
}

/// Атомарно перепаковывает `flac-mp4` файл на месте в стандартный `.flac`.
pub fn remux_flac_mp4_in_place(path: &Path) -> Result<()> {
    let tmp = tmp_remux_path(path);
    let res = remux_flac_mp4(path, &tmp);
    if let Err(e) = res {
        let _ = fs::remove_file(&tmp);
        return Err(e);
    }
    if let Err(e) = fs::rename(&tmp, path) {
        let _ = fs::remove_file(&tmp);
        return Err(e.into());
    }
    Ok(())
}

fn tmp_remux_path(path: &Path) -> std::path::PathBuf {
    let mut os = path.as_os_str().to_os_string();
    os.push(".remux.tmp");
    std::path::PathBuf::from(os)
}

struct FlacTrackInfo {
    dfla_metadata_blocks: Vec<u8>,
    samples: Vec<(u64, u32)>,
}

fn read_top_level_box(file: &mut File, file_len: u64, target: &[u8; 4]) -> Result<Option<Vec<u8>>> {
    let mut pos = 0u64;
    file.seek(SeekFrom::Start(0))?;
    while pos + 8 <= file_len {
        let mut hdr = [0u8; 8];
        file.read_exact(&mut hdr)?;
        let size32 = u32::from_be_bytes([hdr[0], hdr[1], hdr[2], hdr[3]]);
        let fourcc = [hdr[4], hdr[5], hdr[6], hdr[7]];
        let (box_size, header_len) = match size32 {
            0 => (file_len - pos, 8u64),
            1 => {
                let mut ext = [0u8; 8];
                file.read_exact(&mut ext)?;
                (u64::from_be_bytes(ext), 16u64)
            }
            n => (n as u64, 8u64),
        };
        ensure!(
            box_size >= header_len && pos + box_size <= file_len,
            "некорректный размер бокса в MP4"
        );
        let payload_len = box_size - header_len;
        if &fourcc == target {
            ensure!(payload_len <= 64 * 1024 * 1024, "слишком большой бокс moov");
            let mut data = vec![0u8; payload_len as usize];
            file.read_exact(&mut data)?;
            return Ok(Some(data));
        }
        pos += box_size;
        file.seek(SeekFrom::Start(pos))?;
    }
    Ok(None)
}

struct BoxSlice<'a> {
    fourcc: [u8; 4],
    payload: &'a [u8],
}

fn iter_boxes(mut data: &[u8]) -> Result<Vec<BoxSlice<'_>>> {
    let mut out = Vec::new();
    while data.len() >= 8 {
        let size32 = u32::from_be_bytes([data[0], data[1], data[2], data[3]]);
        let fourcc = [data[4], data[5], data[6], data[7]];
        let (box_size, header_len) = match size32 {
            0 => (data.len(), 8usize),
            1 => {
                ensure!(data.len() >= 16, "усечённый 64-битный заголовок бокса");
                let size64 = u64::from_be_bytes(data[8..16].try_into().unwrap());
                (
                    usize::try_from(size64).context("размер бокса не помещается в usize")?,
                    16usize,
                )
            }
            n => (n as usize, 8usize),
        };
        ensure!(
            box_size >= header_len && box_size <= data.len(),
            "некорректный размер вложенного бокса"
        );
        out.push(BoxSlice {
            fourcc,
            payload: &data[header_len..box_size],
        });
        data = &data[box_size..];
    }
    Ok(out)
}

fn find_box<'a>(data: &'a [u8], target: &[u8; 4]) -> Result<Option<&'a [u8]>> {
    Ok(iter_boxes(data)?
        .into_iter()
        .find(|b| &b.fourcc == target)
        .map(|b| b.payload))
}

fn parse_flac_track(moov: &[u8]) -> Result<FlacTrackInfo> {
    for b in iter_boxes(moov)? {
        if &b.fourcc != b"trak" {
            continue;
        }
        let Some(mdia) = find_box(b.payload, b"mdia")? else {
            continue;
        };
        let Some(minf) = find_box(mdia, b"minf")? else {
            continue;
        };
        let Some(stbl) = find_box(minf, b"stbl")? else {
            continue;
        };
        let Some(stsd) = find_box(stbl, b"stsd")? else {
            continue;
        };
        let Some(dfla) = parse_dfla_from_stsd(stsd)? else {
            continue;
        };
        let stsz = find_box(stbl, b"stsz")?.ok_or_else(|| anyhow!("в stbl отсутствует stsz"))?;
        let stsc = find_box(stbl, b"stsc")?.ok_or_else(|| anyhow!("в stbl отсутствует stsc"))?;
        let chunk_offsets = if let Some(stco) = find_box(stbl, b"stco")? {
            parse_stco(stco)?
        } else if let Some(co64) = find_box(stbl, b"co64")? {
            parse_co64(co64)?
        } else {
            bail!("в stbl отсутствуют stco/co64");
        };

        let sample_sizes = parse_stsz(stsz)?;
        let stsc_entries = parse_stsc(stsc)?;
        let samples = build_sample_table(&sample_sizes, &chunk_offsets, &stsc_entries)?;

        return Ok(FlacTrackInfo {
            dfla_metadata_blocks: dfla,
            samples,
        });
    }
    bail!("в MP4-файле не найдена дорожка FLAC (dfLa)")
}

fn parse_dfla_from_stsd(stsd: &[u8]) -> Result<Option<Vec<u8>>> {
    ensure!(stsd.len() >= 8, "слишком короткий stsd");
    let entries = &stsd[8..];
    for entry in iter_boxes(entries)? {
        if &entry.fourcc != b"fLaC" {
            continue;
        }
        // AudioSampleEntry: 28 байт фиксированных полей перед дочерними боксами.
        ensure!(
            entry.payload.len() >= 28,
            "слишком короткий AudioSampleEntry fLaC"
        );
        let children = &entry.payload[28..];
        if let Some(dfla) = find_box(children, b"dfLa")? {
            ensure!(dfla.len() >= 4 + 38, "слишком короткий бокс dfLa");
            let blocks = normalize_flac_metadata_blocks(&dfla[4..])?;
            return Ok(Some(blocks));
        }
    }
    Ok(None)
}

/// Проверяет структуру METADATA_BLOCKs из `dfLa` и гарантирует, что у последнего блока выставлен бит is-last.
fn normalize_flac_metadata_blocks(raw: &[u8]) -> Result<Vec<u8>> {
    let mut out = raw.to_vec();
    let mut pos = 0usize;
    let mut last_header_pos = None;
    while pos < out.len() {
        ensure!(
            pos + 4 <= out.len(),
            "усечённый заголовок METADATA_BLOCK в dfLa"
        );
        let is_last = (out[pos] & 0x80) != 0;
        let len = u32::from_be_bytes([0, out[pos + 1], out[pos + 2], out[pos + 3]]) as usize;
        ensure!(
            pos + 4 + len <= out.len(),
            "усечённый METADATA_BLOCK в dfLa"
        );
        out[pos] &= 0x7f;
        last_header_pos = Some(pos);
        pos += 4 + len;
        if is_last {
            out.truncate(pos);
            break;
        }
    }
    let last_pos = last_header_pos.ok_or_else(|| anyhow!("пустой бокс dfLa"))?;
    out[last_pos] |= 0x80;
    Ok(out)
}

fn parse_stsz(stsz: &[u8]) -> Result<Vec<u32>> {
    ensure!(stsz.len() >= 12, "слишком короткий stsz");
    let uniform_size = u32::from_be_bytes(stsz[4..8].try_into().unwrap());
    let count = u32::from_be_bytes(stsz[8..12].try_into().unwrap()) as usize;
    if uniform_size != 0 {
        return Ok(vec![uniform_size; count]);
    }
    ensure!(stsz.len() >= 12 + count * 4, "усечённая таблица stsz");
    let mut sizes = Vec::with_capacity(count);
    for i in 0..count {
        let base = 12 + i * 4;
        sizes.push(u32::from_be_bytes(stsz[base..base + 4].try_into().unwrap()));
    }
    Ok(sizes)
}

fn parse_stco(stco: &[u8]) -> Result<Vec<u64>> {
    ensure!(stco.len() >= 8, "слишком короткий stco");
    let count = u32::from_be_bytes(stco[4..8].try_into().unwrap()) as usize;
    ensure!(stco.len() >= 8 + count * 4, "усечённая таблица stco");
    let mut offsets = Vec::with_capacity(count);
    for i in 0..count {
        let base = 8 + i * 4;
        offsets.push(u32::from_be_bytes(stco[base..base + 4].try_into().unwrap()) as u64);
    }
    Ok(offsets)
}

fn parse_co64(co64: &[u8]) -> Result<Vec<u64>> {
    ensure!(co64.len() >= 8, "слишком короткий co64");
    let count = u32::from_be_bytes(co64[4..8].try_into().unwrap()) as usize;
    ensure!(co64.len() >= 8 + count * 8, "усечённая таблица co64");
    let mut offsets = Vec::with_capacity(count);
    for i in 0..count {
        let base = 8 + i * 8;
        offsets.push(u64::from_be_bytes(co64[base..base + 8].try_into().unwrap()));
    }
    Ok(offsets)
}

struct StscEntry {
    first_chunk: u32,
    samples_per_chunk: u32,
}

fn parse_stsc(stsc: &[u8]) -> Result<Vec<StscEntry>> {
    ensure!(stsc.len() >= 8, "слишком короткий stsc");
    let count = u32::from_be_bytes(stsc[4..8].try_into().unwrap()) as usize;
    ensure!(stsc.len() >= 8 + count * 12, "усечённая таблица stsc");
    let mut entries = Vec::with_capacity(count);
    for i in 0..count {
        let base = 8 + i * 12;
        let first_chunk = u32::from_be_bytes(stsc[base..base + 4].try_into().unwrap());
        let samples_per_chunk = u32::from_be_bytes(stsc[base + 4..base + 8].try_into().unwrap());
        entries.push(StscEntry {
            first_chunk,
            samples_per_chunk,
        });
    }
    ensure!(!entries.is_empty(), "пустая таблица stsc");
    Ok(entries)
}

fn build_sample_table(
    sample_sizes: &[u32],
    chunk_offsets: &[u64],
    stsc: &[StscEntry],
) -> Result<Vec<(u64, u32)>> {
    let mut out = Vec::with_capacity(sample_sizes.len());
    let mut sample_idx = 0usize;
    let mut stsc_idx = 0usize;

    for (chunk_zero_based, &chunk_offset) in chunk_offsets.iter().enumerate() {
        let chunk_num = (chunk_zero_based as u32) + 1;
        while stsc_idx + 1 < stsc.len() && stsc[stsc_idx + 1].first_chunk <= chunk_num {
            stsc_idx += 1;
        }
        let samples_in_chunk = stsc[stsc_idx].samples_per_chunk as usize;
        let mut offset = chunk_offset;
        for _ in 0..samples_in_chunk {
            if sample_idx >= sample_sizes.len() {
                break;
            }
            let size = sample_sizes[sample_idx];
            out.push((offset, size));
            offset = offset
                .checked_add(size as u64)
                .ok_or_else(|| anyhow!("переполнение смещения сэмпла"))?;
            sample_idx += 1;
        }
        if sample_idx >= sample_sizes.len() {
            break;
        }
    }

    ensure!(
        out.len() == sample_sizes.len(),
        "не удалось собрать все сэмплы FLAC: {} из {}",
        out.len(),
        sample_sizes.len()
    );
    Ok(out)
}

/// Приводит расширение экспортируемого файла в соответствие с реальным кодеком.
/// Для `flac-mp4` сначала пытается перепаковать файл в чистый `.flac`.
pub fn finalize_exported_audio(path: &Path, codec: &str) -> Result<std::path::PathBuf> {
    let codec_lc = codec.to_ascii_lowercase();
    let wants_flac = path
        .extension()
        .and_then(|e| e.to_str())
        .is_some_and(|e| e.eq_ignore_ascii_case("flac"));

    if codec_lc == "flac-mp4" || (wants_flac && is_mp4_file(path).unwrap_or(false)) {
        if remux_flac_mp4_in_place(path).is_ok() {
            return Ok(path.to_path_buf());
        }
        // Если ремукс не удался, сохраняем честное расширение .m4a.
        let m4a = path.with_extension("m4a");
        if m4a != path {
            fs::rename(path, &m4a)?;
            return Ok(m4a);
        }
        return Ok(path.to_path_buf());
    }

    let expected_ext = match codec_lc.as_str() {
        "flac" => "flac",
        "aac-mp4" | "he-aac-mp4" | "aac" | "he-aac" | "m4a" | "mp4" => "m4a",
        "mp3" => "mp3",
        _ => return Ok(path.to_path_buf()),
    };

    let current_ext = path.extension().and_then(|e| e.to_str()).unwrap_or("");
    if !current_ext.eq_ignore_ascii_case(expected_ext) {
        let corrected = path.with_extension(expected_ext);
        fs::rename(path, &corrected)?;
        return Ok(corrected);
    }

    Ok(path.to_path_buf())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn make_box(fourcc: &[u8; 4], payload: &[u8]) -> Vec<u8> {
        let size = (8 + payload.len()) as u32;
        let mut out = Vec::with_capacity(size as usize);
        out.extend_from_slice(&size.to_be_bytes());
        out.extend_from_slice(fourcc);
        out.extend_from_slice(payload);
        out
    }

    #[test]
    fn remuxes_synthetic_flac_mp4_to_raw_flac() {
        let frame1 = b"\xff\xf8\x69\x18FRAME_ONE";
        let frame2 = b"\xff\xf8\x69\x18FRAME_TWO_LONGER";

        let ftyp = make_box(b"ftyp", b"isom\x00\x00\x02\x00isommp41");

        // STREAMINFO metadata block: header (4 bytes, is_last=1, type=0, len=34) + 34 bytes
        let mut streaminfo = vec![0x80, 0x00, 0x00, 34];
        streaminfo.extend_from_slice(&[0x10; 34]);
        let mut dfla_payload = vec![0u8; 4]; // version + flags
        dfla_payload.extend_from_slice(&streaminfo);
        let dfla = make_box(b"dfLa", &dfla_payload);

        let mut flac_entry_payload = vec![0u8; 28]; // AudioSampleEntry fixed header
        flac_entry_payload.extend_from_slice(&dfla);
        let flac_entry = make_box(b"fLaC", &flac_entry_payload);

        let mut stsd_payload = vec![0, 0, 0, 0, 0, 0, 0, 1]; // v+f, entry_count=1
        stsd_payload.extend_from_slice(&flac_entry);
        let stsd = make_box(b"stsd", &stsd_payload);

        let mut stsz_payload = vec![0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2]; // count=2
        stsz_payload.extend_from_slice(&(frame1.len() as u32).to_be_bytes());
        stsz_payload.extend_from_slice(&(frame2.len() as u32).to_be_bytes());
        let stsz = make_box(b"stsz", &stsz_payload);

        let mut stsc_payload = vec![0, 0, 0, 0, 0, 0, 0, 1]; // entry_count=1
        stsc_payload.extend_from_slice(&1u32.to_be_bytes()); // first_chunk
        stsc_payload.extend_from_slice(&2u32.to_be_bytes()); // samples_per_chunk
        stsc_payload.extend_from_slice(&1u32.to_be_bytes()); // sample_desc_idx
        let stsc = make_box(b"stsc", &stsc_payload);

        // Вычисляем смещение mdat payload: ftyp + moov + 8-байтный заголовок mdat.
        // Сначала соберём с нулевым stco, чтобы узнать точный размер moov.
        let build_moov = |chunk_offset: u32| {
            let mut stco_payload = vec![0, 0, 0, 0, 0, 0, 0, 1];
            stco_payload.extend_from_slice(&chunk_offset.to_be_bytes());
            let stco = make_box(b"stco", &stco_payload);

            let mut stbl_payload = Vec::new();
            stbl_payload.extend_from_slice(&stsd);
            stbl_payload.extend_from_slice(&stsz);
            stbl_payload.extend_from_slice(&stsc);
            stbl_payload.extend_from_slice(&stco);
            let stbl = make_box(b"stbl", &stbl_payload);
            let minf = make_box(b"minf", &stbl);
            let mdia = make_box(b"mdia", &minf);
            let trak = make_box(b"trak", &mdia);
            make_box(b"moov", &trak)
        };

        let moov_len = build_moov(0).len();
        let mdat_payload_offset = (ftyp.len() + moov_len + 8) as u32;
        let moov = build_moov(mdat_payload_offset);

        let mut mdat_payload = Vec::new();
        mdat_payload.extend_from_slice(frame1);
        mdat_payload.extend_from_slice(frame2);
        let mdat = make_box(b"mdat", &mdat_payload);

        let mut mp4 = Vec::new();
        mp4.extend_from_slice(&ftyp);
        mp4.extend_from_slice(&moov);
        mp4.extend_from_slice(&mdat);

        let dir = std::env::temp_dir().join(format!("ymusic_remux_test_{}", std::process::id()));
        let _ = fs::create_dir_all(&dir);
        let path = dir.join("track.flac");
        fs::write(&path, &mp4).unwrap();

        assert!(is_mp4_file(&path).unwrap());
        let final_path = finalize_exported_audio(&path, "flac-mp4").unwrap();
        assert_eq!(final_path, path);

        let out = fs::read(&path).unwrap();
        let mut expected = Vec::new();
        expected.extend_from_slice(b"fLaC");
        expected.extend_from_slice(&streaminfo);
        expected.extend_from_slice(frame1);
        expected.extend_from_slice(frame2);
        assert_eq!(out, expected);

        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn corrects_extension_on_fallback_codec() {
        let dir = std::env::temp_dir().join(format!("ymusic_ext_test_{}", std::process::id()));
        let _ = fs::create_dir_all(&dir);
        let path = dir.join("track.flac");
        fs::write(&path, b"ID3dummy").unwrap();

        let final_path = finalize_exported_audio(&path, "mp3").unwrap();
        assert_eq!(final_path, dir.join("track.mp3"));
        assert!(final_path.exists());
        assert!(!path.exists());

        let _ = fs::remove_dir_all(&dir);
    }
}
