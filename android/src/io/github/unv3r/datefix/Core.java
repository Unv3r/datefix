package io.github.unv3r.datefix;

import android.media.ExifInterface;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.RandomAccessFile;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Calendar;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Tarih bulma ve yazma mantigi (masaustu FotoTarihDuzelt.ps1 ile ayni kurallar). */
final class Core {
    private Core() { }

    interface Progress { void on(int found); }

    /** Klasoru gezer; .nomedia olan (galeride gorunmeyen) klasorleri ve gizli dosyalari atlar. */
    static void walk(File dir, List<Item> out, Set<String> seen, int[] nomedia, Progress pr) {
        File[] fs = dir.listFiles();
        if (fs == null) return;
        for (File f : fs) {
            if (f.getName().equals(".nomedia")) { nomedia[0] += countMedia(dir, false)[0]; return; }
        }
        for (File f : fs) {
            String n = f.getName();
            if (n.startsWith(".")) continue;
            if (f.isDirectory()) { walk(f, out, seen, nomedia, pr); continue; }
            if (!MEDIA.contains(ext(n))) continue;
            if (!seen.add(f.getAbsolutePath())) continue;
            Item it = new Item();
            it.path = f.getAbsolutePath();
            it.name = n;
            it.mtime = f.lastModified();
            out.add(it);
            if (pr != null && out.size() % 250 == 0) pr.on(out.size());
        }
    }

    /** {gorunen, .nomedia yuzunden gizli} medya dosyasi sayisi. respectNomedia=false ise hepsi gorunen sayilir. */
    static int[] countMedia(File dir, boolean respectNomedia) {
        int[] r = {0, 0};
        count(dir, respectNomedia, false, r);
        return r;
    }

    private static void count(File dir, boolean respect, boolean hidden, int[] r) {
        File[] fs = dir.listFiles();
        if (fs == null) return;
        if (respect && !hidden) for (File f : fs) if (f.getName().equals(".nomedia")) { hidden = true; break; }
        for (File f : fs) {
            String n = f.getName();
            if (n.startsWith(".")) continue;
            if (f.isDirectory()) count(f, respect, hidden, r);
            else if (MEDIA.contains(ext(n))) r[hidden ? 1 : 0]++;
        }
    }
    static final Set<String> MEDIA = new HashSet<>(Arrays.asList(
            "jpg", "jpeg", "png", "gif", "bmp", "webp", "heic", "heif", "dng",
            "mp4", "mov", "3gp", "mkv", "avi", "webm",
            "opus", "mp3", "m4a", "aac", "amr", "ogg", "pdf"));
    static final Set<String> VIDEO = new HashSet<>(Arrays.asList("mp4", "mov", "3gp", "m4v"));
    static final Set<String> JPG = new HashSet<>(Arrays.asList("jpg", "jpeg"));

    static final DateTimeFormatter EXIF_FMT = DateTimeFormatter.ofPattern("yyyy:MM:dd HH:mm:ss");
    static final long EPOCH1904 = 2082844800L;   // 1904-01-01 ile 1970-01-01 arasi saniye

    static class Item {
        String path, name;
        long mtime;
        Long nameDate, inside;
        boolean dayOnly, video, jpg, needInside;
        long target;
    }

    static String ext(String n) {
        int i = n.lastIndexOf('.');
        return i < 0 ? "" : n.substring(i + 1).toLowerCase(Locale.ROOT);
    }

    static void analyze(Item it) {
        String e = ext(it.name);
        it.video = VIDEO.contains(e);
        it.jpg = JPG.contains(e);
        parseName(it);
        if (it.jpg) it.inside = readExif(it.path);
        else if (it.video) it.inside = readVideoDate(it.path);
        Long t = it.inside != null ? it.inside : it.nameDate;
        it.target = t == null ? 0 : t;
    }

    static final int OK = 0, FIX = 1, SAME_DAY = 2;

    /** OK: zaten dogru, FIX: listelenecek, SAME_DAY: tarihi zaten ayni gun (saat farki onemsiz), atlanir. */
    static int check(Item it, boolean insideChk) {
        // Icinde cekim tarihi yoksa galeri "eklenme tarihi"ni (10.10.2024) gosterir: gun ayni olsa da gerekli
        if (insideChk && it.inside == null && (it.jpg || it.video)) { it.needInside = true; return FIX; }
        if (Math.abs(it.mtime - it.target) < 2000) return OK;
        if (sameDay(it.mtime, it.target)) return SAME_DAY;
        return FIX;
    }

    static boolean sameDay(long a, long b) {
        Calendar x = Calendar.getInstance(), y = Calendar.getInstance();
        x.setTimeInMillis(a);
        y.setTimeInMillis(b);
        return x.get(Calendar.YEAR) == y.get(Calendar.YEAR) && x.get(Calendar.DAY_OF_YEAR) == y.get(Calendar.DAY_OF_YEAR);
    }

    // ------------------------------------------------------------------ dosya adindan tarih
    static final Pattern P1 = Pattern.compile("(?<!\\d)((?:19|20)\\d{2})(\\d{2})(\\d{2})[_\\-\\s.]?(\\d{2})(\\d{2})(\\d{2})");
    static final Pattern P2 = Pattern.compile("(?<!\\d)((?:19|20)\\d{2})[-_.](\\d{2})[-_.](\\d{2})[ _\\-T]+(\\d{2})[-_.:h](\\d{2})[-_.:m](\\d{2})");
    static final Pattern P3 = Pattern.compile("(?<!\\d)((?:19|20)\\d{2})(\\d{2})(\\d{2})-WA(\\d{1,5})", Pattern.CASE_INSENSITIVE);
    static final Pattern P4 = Pattern.compile("(?<!\\d)((?:19|20)\\d{2})[-_.]?(\\d{2})[-_.]?(\\d{2})(?!\\d)");
    static final Pattern P5 = Pattern.compile("(?<!\\d)(1\\d{12})(?!\\d)");

    static long toMs(LocalDateTime t) { return t.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli(); }

    static Long safe(String y, String mo, String d, int h, int mi, int s) {
        try {
            LocalDateTime t = LocalDateTime.of(Integer.parseInt(y), Integer.parseInt(mo), Integer.parseInt(d), h, mi, s);
            long ms = toMs(t);
            if (t.getYear() < 1990 || ms > System.currentTimeMillis() + 86400000L) return null;
            return ms;
        } catch (Exception e) { return null; }
    }

    static int ii(String s) { return Integer.parseInt(s); }

    static void parseName(Item it) {
        String n = it.name;
        int dot = n.lastIndexOf('.');
        if (dot > 0) n = n.substring(0, dot);
        Matcher m = P1.matcher(n);
        if (m.find()) {
            Long v = safe(m.group(1), m.group(2), m.group(3), ii(m.group(4)), ii(m.group(5)), ii(m.group(6)));
            if (v != null) { it.nameDate = v; return; }
        }
        m = P2.matcher(n);
        if (m.find()) {
            Long v = safe(m.group(1), m.group(2), m.group(3), ii(m.group(4)), ii(m.group(5)), ii(m.group(6)));
            if (v != null) { it.nameDate = v; return; }
        }
        m = P3.matcher(n);   // WhatsApp: 12:00 + WA sirasi saniye olarak (sira korunsun)
        if (m.find()) {
            Long v = safe(m.group(1), m.group(2), m.group(3), 12, 0, 0);
            if (v != null) { it.dayOnly = true; it.nameDate = v + ii(m.group(4)) * 1000L; return; }
        }
        m = P4.matcher(n);
        if (m.find()) {
            Long v = safe(m.group(1), m.group(2), m.group(3), 12, 0, 0);
            if (v != null) { it.dayOnly = true; it.nameDate = v; return; }
        }
        m = P5.matcher(n);
        if (m.find()) {
            long ms = Long.parseLong(m.group(1));
            if (ms >= 1104537600000L && ms <= System.currentTimeMillis() + 86400000L) it.nameDate = ms;
        }
    }

    // ------------------------------------------------------------------ JPG EXIF
    static Long readExif(String path) {
        try {
            ExifInterface e = new ExifInterface(path);
            for (String tag : new String[]{ExifInterface.TAG_DATETIME_ORIGINAL, ExifInterface.TAG_DATETIME_DIGITIZED, ExifInterface.TAG_DATETIME}) {
                String s = e.getAttribute(tag);
                if (s == null) continue;
                try {
                    LocalDateTime t = LocalDateTime.parse(s.trim(), EXIF_FMT);
                    if (t.getYear() >= 1990) return toMs(t);
                } catch (Exception ignored) { }
            }
        } catch (Exception ignored) { }
        return null;
    }

    /** EXIF'i olmayan JPG'ye kayipsiz EXIF blogu ekler (DateTime, DateTimeOriginal, DateTimeDigitized). */
    static byte[] exifSegment(long ms) {
        String s = LocalDateTime.ofInstant(Instant.ofEpochMilli(ms), ZoneId.systemDefault()).format(EXIF_FMT);
        byte[] sb = new byte[20];
        System.arraycopy(s.getBytes(StandardCharsets.ISO_8859_1), 0, sb, 0, 19);
        ByteBuffer t = ByteBuffer.allocate(128).order(ByteOrder.LITTLE_ENDIAN);
        t.put(new byte[]{0x49, 0x49, 0x2A, 0x00}).putInt(8);
        t.putShort((short) 2);
        t.putShort((short) 0x0132).putShort((short) 2).putInt(20).putInt(38);
        t.putShort((short) 0x8769).putShort((short) 4).putInt(1).putInt(58);
        t.putInt(0);
        t.put(sb);                                   // 38..57
        t.putShort((short) 2);                       // Exif IFD @58
        t.putShort((short) 0x9003).putShort((short) 2).putInt(20).putInt(88);
        t.putShort((short) 0x9004).putShort((short) 2).putInt(20).putInt(108);
        t.putInt(0);
        t.put(sb).put(sb);                           // 88..127
        byte[] tiff = t.array();
        int len = 2 + 6 + tiff.length;
        byte[] seg = new byte[4 + 6 + tiff.length];
        seg[0] = (byte) 0xFF; seg[1] = (byte) 0xE1; seg[2] = (byte) (len >> 8); seg[3] = (byte) len;
        seg[4] = 'E'; seg[5] = 'x'; seg[6] = 'i'; seg[7] = 'f'; seg[8] = 0; seg[9] = 0;
        System.arraycopy(tiff, 0, seg, 10, tiff.length);
        return seg;
    }

    static String addExif(String path, long ms) {
        try {
            File f = new File(path);
            byte[] b = Files.readAllBytes(f.toPath());
            if (b.length < 4 || (b[0] & 0xFF) != 0xFF || (b[1] & 0xFF) != 0xD8) return "jpg-degil";
            int pos = 2, insertAt = 2;
            while (pos + 4 < b.length && (b[pos] & 0xFF) == 0xFF) {
                int marker = b[pos + 1] & 0xFF;
                if (marker == 0xDA || marker == 0xD9) break;
                int segLen = (b[pos + 2] & 0xFF) * 256 + (b[pos + 3] & 0xFF);
                if (marker == 0xE1 && pos + 10 < b.length
                        && new String(b, pos + 4, 4, StandardCharsets.ISO_8859_1).equals("Exif")) return "zaten-var";
                if (marker == 0xE0 && pos == 2) insertAt = pos + 2 + segLen;   // JFIF'ten sonra
                pos += 2 + segLen;
            }
            byte[] seg = exifSegment(ms);
            byte[] out = new byte[b.length + seg.length];
            System.arraycopy(b, 0, out, 0, insertAt);
            System.arraycopy(seg, 0, out, insertAt, seg.length);
            System.arraycopy(b, insertAt, out, insertAt + seg.length, b.length - insertAt);
            writeSafely(f, out);
            return "yazildi";
        } catch (Exception e) { return "hata: " + e.getMessage(); }
    }

    static void writeSafely(File f, byte[] data) throws IOException {
        File tmp = new File(f.getParentFile(), ".ftd_tmp_" + f.getName());
        try (FileOutputStream o = new FileOutputStream(tmp)) { o.write(data); o.getFD().sync(); }
        if (!tmp.renameTo(f)) {
            try (FileOutputStream o = new FileOutputStream(f)) { o.write(data); o.getFD().sync(); }
            tmp.delete();
        }
    }

    // ------------------------------------------------------------------ video (MP4/MOV/3GP)
    static long be(byte[] b, int p, int n) {
        long v = 0;
        for (int i = 0; i < n; i++) v = (v << 8) | (b[p + i] & 0xFF);
        return v;
    }

    static void putBe(byte[] b, int p, long v, int n) {
        for (int i = n - 1; i >= 0; i--) { b[p + i] = (byte) (v & 0xFF); v >>>= 8; }
    }

    /** moov kutusunun konumu ve boyutu, ya da null */
    static long[] findMoov(RandomAccessFile f) throws IOException {
        long pos = 0, len = f.length();
        byte[] h = new byte[16];
        while (pos + 8 <= len) {
            f.seek(pos);
            int r = f.read(h, 0, 16);
            if (r < 8) return null;
            long size = be(h, 0, 4);
            String type = new String(h, 4, 4, StandardCharsets.ISO_8859_1);
            if (size == 1) { if (r < 16) return null; size = be(h, 8, 8); }
            else if (size == 0) size = len - pos;
            if (size < 8) return null;
            if (type.equals("moov")) {
                if (size > 64L * 1024 * 1024 || pos + size > len) return null;
                return new long[]{pos, size};
            }
            pos += size;
        }
        return null;
    }

    /** mvhd/tkhd/mdhd: {mvhd mi (1/0), surum, tarih alani ofseti} */
    static void timeBoxes(byte[] b, int start, int end, List<int[]> out) {
        int p = start;
        while (p + 8 <= end) {
            long size = be(b, p, 4);
            String t = new String(b, p + 4, 4, StandardCharsets.ISO_8859_1);
            int hdr = 8;
            if (size == 1) { if (p + 16 > end) break; size = be(b, p + 8, 8); hdr = 16; }
            else if (size == 0) size = end - p;
            if (size < 8 || p + size > end) break;
            if (t.equals("trak") || t.equals("mdia")) timeBoxes(b, p + hdr, (int) (p + size), out);
            else if (t.equals("mvhd") || t.equals("tkhd") || t.equals("mdhd")) {
                int ver = b[p + hdr] & 0xFF;
                int off = p + hdr + 4;
                if (off + (ver == 1 ? 16 : 8) <= p + size) out.add(new int[]{t.equals("mvhd") ? 1 : 0, ver, off});
            }
            p += (int) size;
        }
    }

    static Long readVideoDate(String path) {
        try (RandomAccessFile f = new RandomAccessFile(path, "r")) {
            long[] mv = findMoov(f);
            if (mv == null) return null;
            byte[] b = new byte[(int) mv[1]];
            f.seek(mv[0]);
            f.readFully(b);
            ArrayList<int[]> l = new ArrayList<>();
            timeBoxes(b, 8, b.length, l);
            for (int[] e : l) {
                if (e[0] != 1) continue;
                long secs = e[1] == 1 ? be(b, e[2], 8) : be(b, e[2], 4);
                if (secs <= 0) return null;
                long ms = (secs - EPOCH1904) * 1000L;
                if (ms < 631152000000L || ms > System.currentTimeMillis() + 86400000L) return null;   // 1990 oncesi / gelecek
                return ms;
            }
        } catch (Exception ignored) { }
        return null;
    }

    /** Ust seviye kutular dosyanin sonuna tam oturuyor mu (boyutu 0 olan "sona kadar" kutu yok)? */
    static boolean chainOk(RandomAccessFile f) throws IOException {
        long len = f.length(), pos = 0;
        byte[] h = new byte[16];
        while (pos < len) {
            f.seek(pos);
            int r = f.read(h, 0, 16);
            if (r < 8) return false;
            long size = be(h, 0, 4);
            if (size == 1) { if (r < 16) return false; size = be(h, 8, 8); }
            else if (size == 0) return false;
            if (size < 8) return false;
            pos += size;
        }
        return pos == len;
    }

    static String setVideoDate(String path, long ms) {
        try (RandomAccessFile f = new RandomAccessFile(path, "rw")) {
            long[] mv = findMoov(f);
            if (mv == null) return "video-okunamadi";
            byte[] b = new byte[(int) mv[1]];
            f.seek(mv[0]);
            f.readFully(b);
            ArrayList<int[]> l = new ArrayList<>();
            timeBoxes(b, 8, b.length, l);
            if (l.isEmpty()) return "video-okunamadi";
            long secs = ms / 1000L + EPOCH1904;
            for (int[] e : l) {
                if (e[1] == 1) { putBe(b, e[2], secs, 8); putBe(b, e[2] + 8, secs, 8); }
                else { putBe(b, e[2], secs, 4); putBe(b, e[2] + 4, secs, 4); }
            }
            f.seek(mv[0]);
            f.write(b);
            // Xiaomi Galeri boyutu degismeyen dosyayi yeniden okumuyor: sona 8 baytlik bos 'free' kutusu
            if (chainOk(f)) { f.seek(f.length()); f.write(new byte[]{0, 0, 0, 8, 'f', 'r', 'e', 'e'}); }
            f.getFD().sync();
            return "yazildi";
        } catch (Exception e) { return "hata: " + e.getMessage(); }
    }

}
