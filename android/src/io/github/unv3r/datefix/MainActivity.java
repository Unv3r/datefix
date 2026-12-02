package io.github.unv3r.datefix;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.RippleDrawable;
import android.media.MediaScannerConnection;
import android.net.Uri;
import android.os.Bundle;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.widget.ArrayAdapter;
import android.widget.Button;
import android.widget.CheckBox;
import android.widget.LinearLayout;
import android.widget.ListView;
import android.widget.ProgressBar;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;
import android.widget.Toast;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStreamReader;
import java.io.OutputStreamWriter;
import java.io.PrintWriter;
import java.nio.charset.StandardCharsets;
import java.text.NumberFormat;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Date;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.concurrent.atomic.AtomicInteger;

import io.github.unv3r.datefix.Core.Item;

/** Datefix - Android arayuzu. Tarih bulma/yazma mantigi Core sinifinda. */
public class MainActivity extends Activity {

    // ------------------------------------------------------------------ renkler
    static final int GREEN = 0xFF2E7D32, GREEN_DARK = 0xFF1B5E20, GREEN_LIGHT = 0xFFE8F5E9;
    static final int BG = 0xFFF2F4F3, CARD = 0xFFFFFFFF, TEXT = 0xFF1F2421, SUB = 0xFF6B7280;
    static final int LINE = 0xFFE5E7EB, RED = 0xFFC62828, RED_LIGHT = 0xFFFDECEA, BLUE = 0xFF1565C0, BLUE_LIGHT = 0xFFE3F2FD;

    /** Onerilen klasorler: {yol, ad, simge} */
    static final String[][] SUGGESTED = {
            {"Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images", "WhatsApp Fotoğrafları", "💬"},
            {"Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Video", "WhatsApp Videoları", "🎥"},
            {"Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Animated Gifs", "WhatsApp GIF'leri", "✨"},
            {"WhatsApp/Media/WhatsApp Images", "WhatsApp Fotoğrafları (eski konum)", "💬"},
            {"WhatsApp/Media/WhatsApp Video", "WhatsApp Videoları (eski konum)", "🎥"},
            {"DCIM/Camera", "Kamera", "📷"},
            {"DCIM/Screenshots", "Ekran görüntüleri", "📱"},
            {"DCIM/WhatsApp", "DCIM › WhatsApp", "💬"},
            {"Pictures/Whatsapp", "Resimler › WhatsApp", "💬"},
            {"Pictures/Screenshots", "Resimler › Ekran görüntüleri", "📱"},
            {"Pictures", "Resimler (tümü)", "🖼️"},
            {"DCIM", "DCIM (tümü)", "🗂️"},
            {"Movies", "Filmler", "🎬"},
            {"Download", "İndirilenler", "⬇️"}};

    final Handler ui = new Handler(Looper.getMainLooper());
    final NumberFormat nf = NumberFormat.getIntegerInstance(new Locale("tr"));
    SharedPreferences prefs;
    String root;
    File rootFile;

    LinearLayout content, permCard, suggestedBox, customBox, resultCard, listCard, listBox;
    Switch swInside;
    TextView headUndo, statA, statB, statC, labA, labB, labC, resultNote, progressText, scanStatus, listTitle;
    ProgressBar progress;
    Button btnScan, btnApply;

    final ArrayList<CheckBox> folderChecks = new ArrayList<>(), customChecks = new ArrayList<>();
    final ArrayList<String> customFolders = new ArrayList<>();
    ArrayList<Item> items = new ArrayList<>();
    boolean busy;

    // ------------------------------------------------------------------ kurulum
    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        getWindow().setStatusBarColor(GREEN_DARK);
        prefs = getSharedPreferences("ayarlar", MODE_PRIVATE);
        rootFile = Environment.getExternalStorageDirectory();
        root = rootFile.getAbsolutePath();
        customFolders.addAll(new ArrayList<>(prefs.getStringSet("custom", new HashSet<>())));

        LinearLayout page = new LinearLayout(this);
        page.setOrientation(LinearLayout.VERTICAL);
        page.setBackgroundColor(BG);
        page.addView(buildHeader());

        ScrollView sv = new ScrollView(this);
        content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setPadding(dp(14), dp(10), dp(14), dp(20));
        sv.addView(content);
        page.addView(sv, new LinearLayout.LayoutParams(-1, 0, 1));
        page.addView(buildBottomBar());

        buildPermCard();
        buildFolderSection();
        buildOptionsSection();
        buildResultSection();

        setContentView(page);
        updateUi();
    }

    @Override
    protected void onResume() {
        super.onResume();
        updateUi();
        if (hasPerm()) countFolders();
    }

    View buildHeader() {
        LinearLayout h = new LinearLayout(this);
        h.setOrientation(LinearLayout.HORIZONTAL);
        h.setGravity(Gravity.CENTER_VERTICAL);
        h.setBackgroundColor(GREEN);
        h.setPadding(dp(18), dp(16), dp(10), dp(16));
        h.setElevation(dp(4));

        LinearLayout t = new LinearLayout(this);
        t.setOrientation(LinearLayout.VERTICAL);
        TextView title = tv("Datefix", 22, Color.WHITE, true);
        TextView sub = tv("Galeri sıralamasını dosya adındaki tarihe göre düzeltir", 13, 0xCCFFFFFF, false);
        t.addView(title);
        t.addView(sub);
        h.addView(t, new LinearLayout.LayoutParams(0, -2, 1));

        headUndo = tv("↶  Geri al", 14, Color.WHITE, true);
        headUndo.setPadding(dp(12), dp(8), dp(12), dp(8));
        headUndo.setBackground(pill(0x33FFFFFF, 0));
        headUndo.setOnClickListener(v -> confirmUndo());
        h.addView(headUndo);
        return h;
    }

    View buildBottomBar() {
        LinearLayout bar = new LinearLayout(this);
        bar.setOrientation(LinearLayout.HORIZONTAL);
        bar.setBackgroundColor(CARD);
        bar.setElevation(dp(10));
        bar.setPadding(dp(14), dp(10), dp(14), dp(14));
        btnScan = bigButton("🔍  Tara", false);
        btnApply = bigButton("✓  Uygula", true);
        btnScan.setOnClickListener(v -> scan());
        btnApply.setOnClickListener(v -> confirmApply());
        LinearLayout.LayoutParams a = new LinearLayout.LayoutParams(0, dp(52), 1);
        a.setMarginEnd(dp(10));
        bar.addView(btnScan, a);
        bar.addView(btnApply, new LinearLayout.LayoutParams(0, dp(52), 1.4f));
        return bar;
    }

    void buildPermCard() {
        permCard = card();
        permCard.setBackground(round(RED_LIGHT, 16, 0));
        permCard.addView(tv("🔒  Dosya erişim izni gerekli", 16, RED, true));
        TextView d = tv("Uygulamanın WhatsApp ve Galeri klasörlerindeki dosyaların tarihini değiştirebilmesi için "
                + "\"Tüm dosyalara erişim\" izni gerekiyor. Dosyalarınız telefondan dışarı gönderilmez.", 13, TEXT, false);
        d.setPadding(0, dp(6), 0, dp(10));
        permCard.addView(d);
        Button b = bigButton("İzni ver", true);
        b.setBackground(ripple(round(RED, 12, 0)));
        b.setOnClickListener(v -> openPermission());
        permCard.addView(b, new LinearLayout.LayoutParams(-1, dp(46)));
        content.addView(permCard);
    }

    void buildFolderSection() {
        content.addView(sectionTitle("1", "Klasörleri seçin"));
        LinearLayout c = card();
        c.setPadding(0, dp(4), 0, dp(4));
        suggestedBox = new LinearLayout(this);
        suggestedBox.setOrientation(LinearLayout.VERTICAL);
        c.addView(suggestedBox);
        customBox = new LinearLayout(this);
        customBox.setOrientation(LinearLayout.VERTICAL);
        c.addView(customBox);

        TextView add = tv("＋  Başka klasör seç…", 15, GREEN, true);
        add.setPadding(dp(18), dp(14), dp(18), dp(14));
        add.setBackground(ripple(null));
        add.setOnClickListener(v -> { if (hasPerm()) browse(rootFile); else toast("Önce dosya erişim iznini verin."); });
        c.addView(divider());
        c.addView(add);
        content.addView(c);
        fillFolders();
    }

    void buildOptionsSection() {
        content.addView(sectionTitle("2", "Seçenekler"));
        LinearLayout c = card();
        swInside = new Switch(this);
        swInside.setText("Fotoğraf ve videoların içine çekim tarihi yaz");
        swInside.setTextSize(15);
        swInside.setTextColor(TEXT);
        swInside.setChecked(prefs.getBoolean("inside", true));
        swInside.setThumbTintList(new ColorStateList(new int[][]{{android.R.attr.state_checked}, {}}, new int[]{GREEN, 0xFFBDBDBD}));
        swInside.setTrackTintList(new ColorStateList(new int[][]{{android.R.attr.state_checked}, {}}, new int[]{0x882E7D32, 0x55000000}));
        swInside.setOnCheckedChangeListener((v, on) -> prefs.edit().putBoolean("inside", on).apply());
        c.addView(swInside);
        TextView d = tv("Galerideki \"Çekim tarihi\" bu bilgiden okunur. WhatsApp fotoğraf ve videolarında bu bilgi yoktur; "
                + "açık bırakmanız önerilir.", 12, SUB, false);
        d.setPadding(0, dp(4), dp(50), 0);
        c.addView(d);
        content.addView(c);
    }

    void buildResultSection() {
        content.addView(sectionTitle("3", "Sonuç"));
        resultCard = card();
        LinearLayout stats = new LinearLayout(this);
        stats.setOrientation(LinearLayout.HORIZONTAL);
        statA = tv("–", 26, TEXT, true); labA = tv("Bulunan", 12, SUB, false);
        statB = tv("–", 26, GREEN, true); labB = tv("Düzeltilecek", 12, SUB, false);
        statC = tv("–", 26, SUB, true); labC = tv("Zaten doğru", 12, SUB, false);
        stats.addView(statBox(statA, labA), new LinearLayout.LayoutParams(0, -2, 1));
        stats.addView(statBox(statB, labB), new LinearLayout.LayoutParams(0, -2, 1));
        stats.addView(statBox(statC, labC), new LinearLayout.LayoutParams(0, -2, 1));
        resultCard.addView(stats);

        progress = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
        progress.setProgressTintList(ColorStateList.valueOf(GREEN));
        progress.setVisibility(View.GONE);
        LinearLayout.LayoutParams pl = new LinearLayout.LayoutParams(-1, dp(8));
        pl.topMargin = dp(12);
        resultCard.addView(progress, pl);
        progressText = tv("", 13, SUB, false);
        progressText.setVisibility(View.GONE);
        resultCard.addView(progressText);

        resultNote = tv("Klasör seçip \"Tara\"ya basın. Hiçbir dosya, siz \"Uygula\" demeden değişmez.", 13, SUB, false);
        resultNote.setPadding(0, dp(10), 0, 0);
        resultCard.addView(resultNote);
        scanStatus = tv("", 13, BLUE, true);
        scanStatus.setVisibility(View.GONE);
        resultCard.addView(scanStatus);
        content.addView(resultCard);

        listCard = card();
        listCard.setPadding(0, dp(6), 0, dp(6));
        listTitle = tv("", 14, TEXT, true);
        listTitle.setPadding(dp(16), dp(8), dp(16), dp(6));
        listCard.addView(listTitle);
        listBox = new LinearLayout(this);
        listBox.setOrientation(LinearLayout.VERTICAL);
        listCard.addView(listBox);
        listCard.setVisibility(View.GONE);
        content.addView(listCard);
    }

    // ------------------------------------------------------------------ gorunum yardimcilari
    int dp(float v) { return (int) (v * getResources().getDisplayMetrics().density + 0.5f); }

    TextView tv(String s, float size, int color, boolean bold) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(size);
        t.setTextColor(color);
        if (bold) t.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        return t;
    }

    GradientDrawable round(int color, int radiusDp, int stroke) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(dp(radiusDp));
        if (stroke != 0) g.setStroke(dp(1.5f), stroke);
        return g;
    }

    GradientDrawable pill(int color, int stroke) { return round(color, 40, stroke); }

    RippleDrawable ripple(android.graphics.drawable.Drawable content) {
        GradientDrawable mask = round(Color.WHITE, 12, 0);
        return new RippleDrawable(ColorStateList.valueOf(0x22000000), content, content == null ? mask : null);
    }

    LinearLayout card() {
        LinearLayout c = new LinearLayout(this);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setBackground(round(CARD, 16, 0));
        c.setElevation(dp(1.5f));
        c.setPadding(dp(16), dp(14), dp(16), dp(14));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.setMargins(0, dp(4), 0, dp(10));
        c.setLayoutParams(lp);
        return c;
    }

    View sectionTitle(String no, String s) {
        LinearLayout r = new LinearLayout(this);
        r.setOrientation(LinearLayout.HORIZONTAL);
        r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(dp(4), dp(12), 0, dp(4));
        TextView n = tv(no, 13, Color.WHITE, true);
        n.setGravity(Gravity.CENTER);
        n.setBackground(pill(GREEN, 0));
        r.addView(n, new LinearLayout.LayoutParams(dp(24), dp(24)));
        TextView t = tv(s, 16, TEXT, true);
        t.setPadding(dp(10), 0, 0, 0);
        r.addView(t);
        return r;
    }

    View divider() {
        View v = new View(this);
        v.setBackgroundColor(LINE);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, 1);
        lp.setMargins(dp(16), 0, dp(16), 0);
        v.setLayoutParams(lp);
        return v;
    }

    Button bigButton(String s, boolean primary) {
        Button b = new Button(this);
        b.setText(s);
        b.setAllCaps(false);
        b.setTextSize(16);
        b.setStateListAnimator(null);
        b.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        b.setTextColor(primary ? Color.WHITE : GREEN);
        b.setBackground(ripple(primary ? round(GREEN, 14, 0) : round(CARD, 14, GREEN)));
        return b;
    }

    View statBox(TextView value, TextView label) {
        LinearLayout l = new LinearLayout(this);
        l.setOrientation(LinearLayout.VERTICAL);
        l.setGravity(Gravity.CENTER_HORIZONTAL);
        value.setGravity(Gravity.CENTER);
        label.setGravity(Gravity.CENTER);
        l.addView(value);
        l.addView(label);
        return l;
    }

    String pretty(String path) {
        String p = path.startsWith(root) ? path.substring(root.length()) : path;
        p = p.replace("/Android/media/com.whatsapp/WhatsApp/Media/", "/WhatsApp/");
        return p.isEmpty() ? "Telefon" : "Telefon" + p.replace("/", " › ");
    }

    // ------------------------------------------------------------------ klasorler
    void fillFolders() {
        suggestedBox.removeAllViews();
        folderChecks.clear();
        Set<String> checked = prefs.getStringSet("checked", new HashSet<>());
        boolean first = true;
        for (String[] s : SUGGESTED) {
            File d = new File(rootFile, s[0]);
            if (hasPerm() && !d.isDirectory()) continue;
            if (!first) suggestedBox.addView(divider());
            first = false;
            suggestedBox.addView(folderRow(s[2], s[1], d.getAbsolutePath(), checked.contains(d.getAbsolutePath()), false, folderChecks));
        }
        fillCustom();
    }

    void fillCustom() {
        customBox.removeAllViews();
        customChecks.clear();
        Set<String> checked = prefs.getStringSet("checked", new HashSet<>());
        for (String p : customFolders) {
            customBox.addView(divider());
            String name = new File(p).getName();
            customBox.addView(folderRow("📁", name, p, checked.contains(p), true, customChecks));
        }
    }

    View folderRow(String icon, String title, String path, boolean checked, boolean removable, List<CheckBox> into) {
        LinearLayout r = new LinearLayout(this);
        r.setOrientation(LinearLayout.HORIZONTAL);
        r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(dp(14), dp(10), dp(8), dp(10));
        r.setBackground(ripple(null));

        TextView ic = tv(icon, 20, TEXT, false);
        ic.setGravity(Gravity.CENTER);
        ic.setBackground(pill(GREEN_LIGHT, 0));
        r.addView(ic, new LinearLayout.LayoutParams(dp(42), dp(42)));

        LinearLayout mid = new LinearLayout(this);
        mid.setOrientation(LinearLayout.VERTICAL);
        mid.setPadding(dp(12), 0, dp(6), 0);
        mid.addView(tv(title, 15, TEXT, true));
        TextView sub = tv(pretty(path), 11.5f, SUB, false);
        sub.setSingleLine();
        sub.setEllipsize(android.text.TextUtils.TruncateAt.START);
        mid.addView(sub);
        TextView cnt = tv(hasPerm() ? "sayılıyor…" : "", 12, GREEN, false);
        cnt.setTag("count");
        mid.addView(cnt);
        r.addView(mid, new LinearLayout.LayoutParams(0, -2, 1));

        CheckBox cb = new CheckBox(this);
        cb.setButtonTintList(ColorStateList.valueOf(GREEN));
        cb.setChecked(checked);
        cb.setTag(path);
        cb.setOnCheckedChangeListener((v, on) -> saveChecked());
        into.add(cb);
        r.addView(cb);

        if (removable) {
            TextView x = tv("✕", 16, SUB, false);
            x.setPadding(dp(10), dp(8), dp(8), dp(8));
            x.setOnClickListener(v -> {
                customFolders.remove(path);
                customChecks.remove(cb);
                prefs.edit().putStringSet("custom", new HashSet<>(customFolders)).apply();
                saveChecked();
                fillCustom();
                countFolders();
            });
            r.addView(x);
        }
        r.setOnClickListener(v -> cb.setChecked(!cb.isChecked()));
        r.setTag(path);
        return r;
    }

    void saveChecked() {
        HashSet<String> s = new HashSet<>();
        for (CheckBox cb : allChecks()) if (cb.isChecked()) s.add((String) cb.getTag());
        prefs.edit().putStringSet("checked", s).apply();
    }

    List<CheckBox> allChecks() {
        ArrayList<CheckBox> a = new ArrayList<>(folderChecks);
        a.addAll(customChecks);
        return a;
    }

    /** Her klasor satirina arka planda dosya sayisini yazar. */
    void countFolders() {
        if (!hasPerm()) return;
        final ArrayList<View> rows = new ArrayList<>();
        for (CheckBox cb : allChecks()) rows.add((View) cb.getParent());
        new Thread(() -> {
            for (View row : rows) {
                String path = (String) row.getTag();
                int[] c = Core.countMedia(new File(path), true);
                String s = c[0] == 0 && c[1] == 0 ? "boş"
                        : nf.format(c[0]) + " fotoğraf/video" + (c[1] > 0 ? "  ·  " + nf.format(c[1]) + " gizli (atlanır)" : "");
                ui.post(() -> {
                    TextView t = row.findViewWithTag("count");
                    if (t != null) t.setText(s);
                });
            }
        }).start();
    }

    void addCustom(String path) {
        for (CheckBox cb : allChecks()) {
            if (path.equals(cb.getTag())) { cb.setChecked(true); toast("Bu klasör zaten listede."); return; }
        }
        customFolders.add(path);
        HashSet<String> ch = new HashSet<>(prefs.getStringSet("checked", new HashSet<>()));
        ch.add(path);
        prefs.edit().putStringSet("custom", new HashSet<>(customFolders)).putStringSet("checked", ch).apply();
        fillCustom();
        countFolders();
    }

    /** Telefonun icinde gezinerek klasor secme penceresi */
    void browse(File start) {
        final File[] cur = {start};
        final ArrayList<File> subs = new ArrayList<>();

        LinearLayout v = new LinearLayout(this);
        v.setOrientation(LinearLayout.VERTICAL);
        v.setPadding(dp(20), dp(6), dp(20), 0);
        TextView where = tv("", 13, GREEN, true);
        where.setPadding(dp(12), dp(10), dp(12), dp(10));
        where.setBackground(round(GREEN_LIGHT, 10, 0));
        v.addView(where);
        TextView info = tv("", 12, SUB, false);
        info.setPadding(dp(4), dp(6), 0, dp(4));
        v.addView(info);
        ListView lv = new ListView(this);
        lv.setDivider(null);
        v.addView(lv, new LinearLayout.LayoutParams(-1, dp(340)));

        AlertDialog dlg = new AlertDialog.Builder(this)
                .setTitle("Klasör seç")
                .setView(v)
                .setPositiveButton("Bu klasörü seç", (d, w) -> addCustom(cur[0].getAbsolutePath()))
                .setNegativeButton("Vazgeç", null)
                .create();

        Runnable load = new Runnable() {
            @Override
            public void run() {
                where.setText(pretty(cur[0].getAbsolutePath()));
                subs.clear();
                File[] fs = cur[0].listFiles();
                int media = 0;
                if (fs != null) {
                    for (File f : fs) {
                        if (f.getName().startsWith(".")) continue;
                        if (f.isDirectory()) subs.add(f);
                        else if (Core.MEDIA.contains(Core.ext(f.getName()))) media++;
                    }
                }
                subs.sort((a, b) -> a.getName().compareToIgnoreCase(b.getName()));
                info.setText(subs.size() + " klasör  ·  bu klasörde doğrudan " + nf.format(media) + " fotoğraf/video");
                ArrayList<String> names = new ArrayList<>();
                boolean atRoot = cur[0].equals(rootFile);
                if (!atRoot) names.add("⬆   Üst klasöre çık");
                for (File f : subs) names.add("📁   " + f.getName());
                lv.setAdapter(new ArrayAdapter<String>(MainActivity.this, android.R.layout.simple_list_item_1, names) {
                    @Override
                    public View getView(int pos, View cv, ViewGroup parent) {
                        TextView t = (TextView) super.getView(pos, cv, parent);
                        t.setTextSize(15);
                        t.setTextColor(!atRoot && pos == 0 ? GREEN : TEXT);
                        t.setMinHeight(dp(48));
                        return t;
                    }
                });
                lv.setOnItemClickListener((p, view, pos, id) -> {
                    if (!atRoot && pos == 0) cur[0] = cur[0].getParentFile();
                    else cur[0] = subs.get(pos - (atRoot ? 0 : 1));
                    run();
                });
            }
        };
        load.run();
        dlg.show();
        dlg.getButton(AlertDialog.BUTTON_POSITIVE).setTextColor(GREEN);
        dlg.getButton(AlertDialog.BUTTON_NEGATIVE).setTextColor(SUB);
    }

    List<String> selectedRoots() {
        ArrayList<String> r = new ArrayList<>();
        for (CheckBox cb : allChecks()) if (cb.isChecked()) r.add((String) cb.getTag());
        return r;
    }

    // ------------------------------------------------------------------ durum
    boolean hasPerm() { return Environment.isExternalStorageManager(); }

    void openPermission() {
        try {
            startActivity(new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                    Uri.parse("package:" + getPackageName())));
        } catch (Exception e) {
            startActivity(new Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION));
        }
    }

    boolean lastPerm;

    void updateUi() {
        boolean perm = hasPerm();
        if (perm != lastPerm && suggestedBox != null) { lastPerm = perm; fillFolders(); }
        permCard.setVisibility(perm ? View.GONE : View.VISIBLE);
        enable(btnScan, perm && !busy);
        enable(btnApply, perm && !busy && !items.isEmpty());
        btnApply.setText(items.isEmpty() ? "✓  Uygula" : "✓  Uygula (" + nf.format(items.size()) + ")");
        headUndo.setEnabled(perm && !busy);
        headUndo.setAlpha(perm && !busy ? 1f : 0.5f);
        if (busy) getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        else getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
    }

    void enable(View v, boolean on) {
        v.setEnabled(on);
        v.setAlpha(on ? 1f : 0.4f);
    }

    void setBusy(boolean b) { busy = b; updateUi(); }

    void toast(String s) { Toast.makeText(this, s, Toast.LENGTH_LONG).show(); }

    void showProgress(int done, int total, String text) {
        ui.post(() -> {
            progress.setVisibility(View.VISIBLE);
            progressText.setVisibility(View.VISIBLE);
            progress.setIndeterminate(total <= 0);
            if (total > 0) { progress.setMax(total); progress.setProgress(done); }
            progressText.setText(text);
        });
    }

    void hideProgress() {
        progress.setVisibility(View.GONE);
        progressText.setVisibility(View.GONE);
    }

    void setStats(String a, String la, String b, String lb, String c, String lc) {
        statA.setText(a); labA.setText(la);
        statB.setText(b); labB.setText(lb);
        statC.setText(c); labC.setText(lc);
    }

    static String fmt(long ms) {
        return new SimpleDateFormat("d MMM yyyy HH:mm", new Locale("tr")).format(new Date(ms));
    }

    // ------------------------------------------------------------------ tarama
    void scan() {
        if (!hasPerm()) { toast("Önce dosya erişim iznini verin."); return; }
        final List<String> roots = selectedRoots();
        if (roots.isEmpty()) { toast("En az bir klasör seçin."); return; }
        final boolean inside = swInside.isChecked();
        items = new ArrayList<>();
        listCard.setVisibility(View.GONE);
        scanStatus.setVisibility(View.GONE);
        setStats("…", "Bulunan", "…", "Düzeltilecek", "…", "Zaten doğru");
        resultNote.setText("");
        setBusy(true);
        showProgress(0, 0, "Dosyalar bulunuyor…");
        new Thread(() -> {
            ArrayList<Item> found = new ArrayList<>();
            LinkedHashSet<String> seen = new LinkedHashSet<>();
            int[] nomedia = {0};
            for (String r : roots) {
                File d = new File(r);
                if (d.isDirectory()) Core.walk(d, found, seen, nomedia, n -> showProgress(0, 0, "Dosyalar bulunuyor… " + nf.format(n)));
            }
            ArrayList<Item> fix = new ArrayList<>();
            int ok = 0, noDate = 0;
            for (int i = 0; i < found.size(); i++) {
                if (i % 50 == 0) showProgress(i, found.size(), "İnceleniyor… " + nf.format(i) + " / " + nf.format(found.size()));
                Item it = found.get(i);
                Core.analyze(it);
                if (it.target == 0) { noDate++; continue; }
                if (Core.check(it, inside) == Core.FIX) fix.add(it); else ok++;   // ayni gun olanlar da "zaten dogru"
            }
            fix.sort((a, b) -> Long.compare(a.target, b.target));
            final int fOk = ok, fNo = noDate, fTotal = found.size();
            ui.post(() -> {
                items = fix;
                hideProgress();
                setStats(nf.format(fTotal), "Bulunan", nf.format(fix.size()), "Düzeltilecek", nf.format(fOk), "Zaten doğru");
                StringBuilder n = new StringBuilder();
                if (fix.isEmpty()) n.append(fTotal == 0 ? "Seçilen klasörlerde fotoğraf/video bulunamadı." : "Hepsi zaten doğru tarihte 👍");
                else n.append("Listeyi kontrol edip \"Uygula\"ya basın.");
                if (fNo > 0) n.append("\n• ").append(nf.format(fNo)).append(" dosyanın adında tarih yok, bunlara dokunulmayacak.");
                if (nomedia[0] > 0) n.append("\n• Galeride görünmeyen klasörlerdeki ").append(nf.format(nomedia[0])).append(" dosya atlandı (ör. WhatsApp › Sent).");
                resultNote.setText(n.toString());
                showList(fix);
                setBusy(false);
            });
        }).start();
    }

    void showList(List<Item> fix) {
        listBox.removeAllViews();
        if (fix.isEmpty()) { listCard.setVisibility(View.GONE); return; }
        int shown = Math.min(fix.size(), 150);
        listTitle.setText("Değişecek dosyalar" + (fix.size() > shown ? "  (ilk " + shown + ")" : ""));
        for (int i = 0; i < shown; i++) {
            Item it = fix.get(i);
            if (i > 0) listBox.addView(divider());
            LinearLayout r = new LinearLayout(this);
            r.setOrientation(LinearLayout.VERTICAL);
            r.setPadding(dp(16), dp(8), dp(16), dp(8));
            LinearLayout top = new LinearLayout(this);
            top.setGravity(Gravity.CENTER_VERTICAL);
            TextView name = tv((it.video ? "🎥  " : "🖼️  ") + it.name, 13.5f, TEXT, true);
            name.setSingleLine();
            name.setEllipsize(android.text.TextUtils.TruncateAt.MIDDLE);
            top.addView(name, new LinearLayout.LayoutParams(0, -2, 1));
            if (it.needInside) {
                TextView badge = tv("+ çekim tarihi", 10.5f, BLUE, true);
                badge.setPadding(dp(8), dp(2), dp(8), dp(2));
                badge.setBackground(pill(BLUE_LIGHT, 0));
                top.addView(badge);
            }
            r.addView(top);
            LinearLayout dates = new LinearLayout(this);
            dates.setPadding(0, dp(3), 0, 0);
            TextView old = tv(fmt(it.mtime), 12.5f, RED, false);
            old.setPaintFlags(old.getPaintFlags() | Paint.STRIKE_THRU_TEXT_FLAG);
            dates.addView(old);
            dates.addView(tv("   →   ", 12.5f, SUB, false));
            dates.addView(tv(fmt(it.target), 12.5f, GREEN, true));
            r.addView(dates);
            listBox.addView(r);
        }
        if (fix.size() > shown) {
            TextView more = tv("… ve " + nf.format(fix.size() - shown) + " dosya daha", 13, SUB, false);
            more.setPadding(dp(16), dp(10), dp(16), dp(6));
            listBox.addView(more);
        }
        listCard.setVisibility(View.VISIBLE);
    }

    // ------------------------------------------------------------------ uygula
    void confirmApply() {
        if (items.isEmpty()) return;
        int in = 0;
        if (swInside.isChecked()) for (Item it : items) if (it.needInside) in++;
        AlertDialog d = new AlertDialog.Builder(this)
                .setTitle("Uygulansın mı?")
                .setMessage(nf.format(items.size()) + " dosyanın tarihi değiştirilecek"
                        + (in > 0 ? ", " + nf.format(in) + " tanesinin içine çekim tarihi yazılacak" : "")
                        + ".\n\nDosya tarihleri istediğiniz zaman \"Geri al\" ile eski haline döndürülebilir.")
                .setPositiveButton("Uygula", (x, w) -> apply())
                .setNegativeButton("Vazgeç", null)
                .show();
        d.getButton(AlertDialog.BUTTON_POSITIVE).setTextColor(GREEN);
        d.getButton(AlertDialog.BUTTON_NEGATIVE).setTextColor(SUB);
    }

    void apply() {
        final boolean inside = swInside.isChecked();
        final ArrayList<Item> work = new ArrayList<>(items);
        setBusy(true);
        listCard.setVisibility(View.GONE);
        scanStatus.setVisibility(View.GONE);
        resultNote.setText("");
        showProgress(0, work.size(), "Uygulanıyor…");
        new Thread(() -> {
            String stamp = new SimpleDateFormat("yyyyMMdd_HHmmss", Locale.ROOT).format(new Date());
            File log = new File(getFilesDir(), "geri_al_" + stamp + ".txt");
            int ok = 0, err = 0, wrote = 0, insideFail = 0;
            ArrayList<String> changed = new ArrayList<>();
            String lastErr = null;
            try (PrintWriter pw = new PrintWriter(new OutputStreamWriter(new FileOutputStream(log), StandardCharsets.UTF_8))) {
                for (int i = 0; i < work.size(); i++) {
                    if (i % 10 == 0) showProgress(i, work.size(), "Uygulanıyor… " + nf.format(i) + " / " + nf.format(work.size()));
                    Item it = work.get(i);
                    pw.println(it.path + "\t" + it.mtime);
                    boolean touched = false;
                    if (inside && it.inside == null && (it.jpg || it.video)) {
                        String r = it.video ? Core.setVideoDate(it.path, it.target) : Core.addExif(it.path, it.target);
                        if (r.equals("yazildi")) { wrote++; touched = true; }
                        else { insideFail++; lastErr = it.name + ": " + r; }
                    }
                    if (new File(it.path).setLastModified(it.target)) { ok++; touched = true; }
                    else { err++; lastErr = it.name + ": tarih ayarlanamadı"; }
                    if (touched) changed.add(it.path);
                }
            } catch (IOException e) {
                lastErr = "Kayıt dosyası yazılamadı: " + e.getMessage();
            }
            final int fOk = ok, fErr = err, fWrote = wrote, fInFail = insideFail;
            final String fLast = lastErr;
            ui.post(() -> {
                items = new ArrayList<>();
                hideProgress();
                setStats(nf.format(fOk), "Düzeltildi", nf.format(fWrote), "İçine yazıldı", nf.format(fErr + fInFail), "Hatalı");
                statC.setTextColor(fErr + fInFail > 0 ? RED : SUB);
                StringBuilder n = new StringBuilder("✅  Bitti. Galeri birkaç dakika içinde güncellenir; güncellenmezse telefonu yeniden başlatın.");
                if (fLast != null) n.append("\n\nSon hata: ").append(fLast);
                resultNote.setText(n.toString());
                setBusy(false);
                mediaScan(changed);
                countFolders();
            });
        }).start();
    }

    /** Galerinin (MediaStore) yeni tarihleri okumasi icin dosyalari yeniden taratir. */
    void mediaScan(List<String> paths) {
        if (paths.isEmpty()) return;
        final int n = paths.size();
        final AtomicInteger c = new AtomicInteger();
        scanStatus.setVisibility(View.VISIBLE);
        scanStatus.setPadding(0, dp(8), 0, 0);
        scanStatus.setText("🔄  Galeri güncelleniyor… 0 / " + nf.format(n));
        MediaScannerConnection.scanFile(getApplicationContext(), paths.toArray(new String[0]), null, (p, uri) -> {
            int k = c.incrementAndGet();
            if (k % 25 == 0 || k == n) ui.post(() -> scanStatus.setText(k == n
                    ? "✔  Galeriye bildirildi (" + nf.format(n) + " dosya)"
                    : "🔄  Galeri güncelleniyor… " + nf.format(k) + " / " + nf.format(n)));
        });
    }

    // ------------------------------------------------------------------ geri al
    File lastLog() {
        File[] logs = getFilesDir().listFiles((d, n) -> n.startsWith("geri_al_") && n.endsWith(".txt"));
        if (logs == null || logs.length == 0) return null;
        Arrays.sort(logs, (a, b) -> a.getName().compareTo(b.getName()));
        return logs[logs.length - 1];
    }

    void confirmUndo() {
        if (busy) return;
        File log = lastLog();
        if (log == null) { toast("Geri alınacak işlem yok."); return; }
        int n = 0;
        try (BufferedReader r = new BufferedReader(new InputStreamReader(new FileInputStream(log), StandardCharsets.UTF_8))) {
            while (r.readLine() != null) n++;
        } catch (IOException ignored) { }
        String w = log.getName().substring(8, 23);
        AlertDialog d = new AlertDialog.Builder(this)
                .setTitle("Son işlem geri alınsın mı?")
                .setMessage(w.substring(6, 8) + "." + w.substring(4, 6) + "." + w.substring(0, 4) + " " + w.substring(9, 11) + ":" + w.substring(11, 13)
                        + " tarihli işlemdeki " + nf.format(n) + " dosyanın tarihi eski haline döner.\n\nİçine yazılan çekim tarihi kalır.")
                .setPositiveButton("Geri al", (x, y) -> undo(log))
                .setNegativeButton("Vazgeç", null)
                .show();
        d.getButton(AlertDialog.BUTTON_POSITIVE).setTextColor(RED);
        d.getButton(AlertDialog.BUTTON_NEGATIVE).setTextColor(SUB);
    }

    void undo(File log) {
        setBusy(true);
        listCard.setVisibility(View.GONE);
        showProgress(0, 0, "Geri alınıyor…");
        new Thread(() -> {
            int ok = 0, err = 0;
            ArrayList<String> changed = new ArrayList<>();
            try (BufferedReader r = new BufferedReader(new InputStreamReader(new FileInputStream(log), StandardCharsets.UTF_8))) {
                String line;
                while ((line = r.readLine()) != null) {
                    int t = line.lastIndexOf('\t');
                    if (t < 0) continue;
                    String p = line.substring(0, t);
                    long m = Long.parseLong(line.substring(t + 1));
                    if (new File(p).setLastModified(m)) { ok++; changed.add(p); } else err++;
                    if ((ok + err) % 50 == 0) showProgress(0, 0, "Geri alınıyor… " + nf.format(ok + err));
                }
            } catch (Exception e) { err++; }
            log.renameTo(new File(log.getPath().replace(".txt", ".geri_alindi")));
            final int fOk = ok, fErr = err;
            ui.post(() -> {
                items = new ArrayList<>();
                hideProgress();
                setStats(nf.format(fOk), "Geri alındı", "–", "", nf.format(fErr), "Hatalı");
                resultNote.setText("↶  Son işlemdeki dosya tarihleri eski haline döndürüldü.");
                setBusy(false);
                mediaScan(changed);
            });
        }).start();
    }
}
