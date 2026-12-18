#!/bin/bash
# Gyro Control: jalankan skrip ini, otomatis membuat seluruh proyek (mod + aplikasi sensor)
set -e
mkdir -p gyro-project && cd gyro-project

mkdir -p "$(dirname '.github/workflows/build.yml')"
cat > '.github/workflows/build.yml' <<'GYRO_EOF'
name: Build
on:
  push:
  workflow_dispatch:

jobs:
  mod:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: 21
      - uses: gradle/actions/setup-gradle@v4
        with:
          gradle-version: "8.14.3"
      - run: gradle build
        working-directory: gyro-mod
      - uses: actions/upload-artifact@v4
        with:
          name: gyro-mod-jar
          path: |
            gyro-mod/build/libs/*.jar
            !gyro-mod/build/libs/*-sources.jar

  sender-app:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: 21
      - uses: gradle/actions/setup-gradle@v4
        with:
          gradle-version: "8.14.3"
      - run: gradle assembleDebug
        working-directory: sender-app
      - uses: actions/upload-artifact@v4
        with:
          name: gyro-sender-apk
          path: sender-app/app/build/outputs/apk/debug/*.apk
GYRO_EOF
mkdir -p "$(dirname 'README.md')"
cat > 'README.md' <<'GYRO_EOF'
# Gyro Control (Fabric 1.21.11) + Gyro Sender (Android)

Mod Fabric tidak bisa membaca sensor HP langsung. Jadi:
- **gyro-mod/** : mod Fabric 1.21.11 (menerima data sensor lewat UDP 127.0.0.1, menu setingan).
- **sender-app/** : aplikasi Android kecil yang membaca giroskop / accelerometer dan mengirimnya ke mod.

## Build
### Tanpa PC (lewat GitHub Actions)
1. Buat repo GitHub, upload seluruh isi folder ini (termasuk folder `.github`).
2. Buka tab Actions -> workflow "Build" -> tunggu selesai.
3. Unduh artifact: `gyro-mod-jar` (file .jar mod) dan `gyro-sender-apk` (file .apk).

### Dengan PC
- Mod: `cd gyro-mod && gradle build` (Gradle 8.14+, JDK 21) -> `build/libs/gyrocontrol-1.0.0.jar`
- App: buka `sender-app` di Android Studio -> Build APK, atau `gradle assembleDebug`.

## Pemakaian
1. Taruh .jar di folder mods (butuh Fabric Loader + Fabric API 1.21.11).
2. Install APK, pilih mode (Giroskop atau Kemiringan), tekan MULAI KIRIM.
3. Buka Minecraft. Di game:
   - Menu setingan: tombol J, atau ketik `/gyro` di chat (cocok untuk layar sentuh).
   - Tombol G: tahan / toggle (sesuai pilihan Aktivasi).
   - `/gyro toggle` = nyalakan/matikan, `/gyro calibrate` = set posisi nol (mode kemiringan).
4. Kalau arah terbalik: pakai Invert X / Invert Y di menu. Kalau memutar HP terasa tidak sesuai, ganti "Sumbu Yaw".

## Setingan (config/gyrocontrol.json)
enabled, activation, sensX, sensY, smoothing, deadzone, invertX, invertY, yawAxis, tiltSens, tiltDeadzone, port.
GYRO_EOF
mkdir -p "$(dirname 'gyro-mod/build.gradle')"
cat > 'gyro-mod/build.gradle' <<'GYRO_EOF'
plugins {
    id 'fabric-loom' version '1.14-SNAPSHOT'
    id 'maven-publish'
}

version = project.mod_version
group = project.maven_group

base {
    archivesName = project.archives_base_name
}

repositories {
}

dependencies {
    minecraft "com.mojang:minecraft:${project.minecraft_version}"
    mappings loom.officialMojangMappings()
    modImplementation "net.fabricmc:fabric-loader:${project.loader_version}"
    modImplementation "net.fabricmc.fabric-api:fabric-api:${project.fabric_version}"
}

processResources {
    inputs.property "version", project.version
    filesMatching("fabric.mod.json") {
        expand "version": inputs.properties.version
    }
}

tasks.withType(JavaCompile).configureEach {
    it.options.release = 21
}

java {
    withSourcesJar()
    sourceCompatibility = JavaVersion.VERSION_21
    targetCompatibility = JavaVersion.VERSION_21
}
GYRO_EOF
mkdir -p "$(dirname 'gyro-mod/gradle.properties')"
cat > 'gyro-mod/gradle.properties' <<'GYRO_EOF'
org.gradle.jvmargs=-Xmx2G
org.gradle.parallel=true
# Versi untuk Minecraft 1.21.11 (cek terbaru di https://fabricmc.net/develop)
minecraft_version=1.21.11
loader_version=0.18.4
fabric_version=0.141.1+1.21.11
mod_version=1.0.0
maven_group=com.gyrocontrol
archives_base_name=gyrocontrol
GYRO_EOF
mkdir -p "$(dirname 'gyro-mod/settings.gradle')"
cat > 'gyro-mod/settings.gradle' <<'GYRO_EOF'
pluginManagement {
    repositories {
        maven { name = 'Fabric'; url = 'https://maven.fabricmc.net/' }
        mavenCentral()
        gradlePluginPortal()
    }
}
GYRO_EOF
mkdir -p "$(dirname 'gyro-mod/src/main/java/com/gyrocontrol/GyroConfig.java')"
cat > 'gyro-mod/src/main/java/com/gyrocontrol/GyroConfig.java' <<'GYRO_EOF'
package com.gyrocontrol;

import com.google.gson.Gson;
import com.google.gson.GsonBuilder;
import net.fabricmc.loader.api.FabricLoader;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;

public class GyroConfig {
    public static GyroConfig INSTANCE = new GyroConfig();
    private static final Gson GSON = new GsonBuilder().setPrettyPrinting().create();

    public boolean enabled = true;
    /** 0 = selalu aktif, 1 = aktif saat tombol ditahan, 2 = toggle dengan tombol */
    public int activation = 0;
    public float sensX = 1.0f;
    public float sensY = 1.0f;
    /** 0.0 (tanpa smoothing) sampai 0.9 (sangat halus) */
    public float smoothing = 0.3f;
    /** derajat per detik */
    public float deadzone = 1.0f;
    public boolean invertX = false;
    public boolean invertY = false;
    /** 0 = putar HP mengitari sumbu atas layar (HP tegak), 1 = mengitari sumbu tegak lurus layar (HP rebah) */
    public int yawAxis = 0;
    /** mode kemiringan: derajat per detik untuk tiap derajat kemiringan */
    public float tiltSens = 1.5f;
    public float tiltDeadzone = 4.0f;
    public int port = 34567;

    private static Path path() {
        return FabricLoader.getInstance().getConfigDir().resolve("gyrocontrol.json");
    }

    public static void load() {
        try {
            Path p = path();
            if (Files.exists(p)) {
                GyroConfig c = GSON.fromJson(Files.readString(p, StandardCharsets.UTF_8), GyroConfig.class);
                if (c != null) INSTANCE = c;
            }
        } catch (Exception e) {
            System.err.println("[GyroControl] gagal membaca config: " + e);
        }
        INSTANCE.sanitize();
        INSTANCE.save();
    }

    public void sanitize() {
        sensX = clamp(sensX, 0.1f, 5f);
        sensY = clamp(sensY, 0.1f, 5f);
        smoothing = clamp(smoothing, 0f, 0.9f);
        deadzone = clamp(deadzone, 0f, 10f);
        tiltSens = clamp(tiltSens, 0.2f, 6f);
        tiltDeadzone = clamp(tiltDeadzone, 0f, 15f);
        if (port < 1024 || port > 65535) port = 34567;
        activation = Math.max(0, Math.min(2, activation));
        yawAxis = Math.max(0, Math.min(1, yawAxis));
    }

    public void save() {
        try {
            Files.writeString(path(), GSON.toJson(this), StandardCharsets.UTF_8);
        } catch (Exception e) {
            System.err.println("[GyroControl] gagal menyimpan config: " + e);
        }
    }

    private static float clamp(float v, float lo, float hi) {
        return Math.max(lo, Math.min(hi, v));
    }
}
GYRO_EOF
mkdir -p "$(dirname 'gyro-mod/src/main/java/com/gyrocontrol/GyroControlClient.java')"
cat > 'gyro-mod/src/main/java/com/gyrocontrol/GyroControlClient.java' <<'GYRO_EOF'
package com.gyrocontrol;

import com.mojang.brigadier.CommandDispatcher;
import net.fabricmc.api.ClientModInitializer;
import net.fabricmc.fabric.api.client.command.v2.ClientCommandManager;
import net.fabricmc.fabric.api.client.command.v2.ClientCommandRegistrationCallback;
import net.fabricmc.fabric.api.client.command.v2.FabricClientCommandSource;
import net.fabricmc.fabric.api.client.event.lifecycle.v1.ClientLifecycleEvents;
import net.fabricmc.fabric.api.client.event.lifecycle.v1.ClientTickEvents;
import net.fabricmc.fabric.api.client.keybinding.v1.KeyBindingHelper;
import net.minecraft.client.KeyMapping;
import net.minecraft.network.chat.Component;
import org.lwjgl.glfw.GLFW;

public class GyroControlClient implements ClientModInitializer {
    public static KeyMapping ACTIVATE;
    public static KeyMapping MENU;

    @Override
    public void onInitializeClient() {
        GyroConfig.load();

        ACTIVATE = KeyBindingHelper.registerKeyBinding(
                new KeyMapping("key.gyrocontrol.activate", GLFW.GLFW_KEY_G, KeyMapping.Category.MISC));
        MENU = KeyBindingHelper.registerKeyBinding(
                new KeyMapping("key.gyrocontrol.menu", GLFW.GLFW_KEY_J, KeyMapping.Category.MISC));

        GyroReceiver.start(GyroConfig.INSTANCE.port);

        ClientTickEvents.END_CLIENT_TICK.register(GyroController::tick);
        ClientLifecycleEvents.CLIENT_STOPPING.register(client -> GyroReceiver.stop());

        ClientCommandRegistrationCallback.EVENT.register((dispatcher, registryAccess) -> registerCommands(dispatcher));
    }

    private static void registerCommands(CommandDispatcher<FabricClientCommandSource> d) {
        d.register(ClientCommandManager.literal("gyro")
                .executes(ctx -> {
                    GyroController.pendingOpen = true; // dibuka di tick berikutnya (setelah chat tertutup)
                    return 1;
                })
                .then(ClientCommandManager.literal("toggle").executes(ctx -> {
                    GyroConfig c = GyroConfig.INSTANCE;
                    c.enabled = !c.enabled;
                    c.save();
                    ctx.getSource().sendFeedback(Component.literal("Gyro: " + (c.enabled ? "ON" : "OFF")));
                    return 1;
                }))
                .then(ClientCommandManager.literal("calibrate").executes(ctx -> {
                    GyroController.calibrate();
                    ctx.getSource().sendFeedback(Component.literal("Gyro: posisi nol dikalibrasi"));
                    return 1;
                })));
    }
}
GYRO_EOF
mkdir -p "$(dirname 'gyro-mod/src/main/java/com/gyrocontrol/GyroController.java')"
cat > 'gyro-mod/src/main/java/com/gyrocontrol/GyroController.java' <<'GYRO_EOF'
package com.gyrocontrol;

import net.minecraft.client.Minecraft;
import net.minecraft.network.chat.Component;

public final class GyroController {
    public static boolean pendingOpen = false;
    private static boolean toggled = false;
    private static double smYaw = 0, smPitch = 0;
    private static float zeroX = 0, zeroY = 0;
    private static boolean tiltWasFresh = false;
    private static boolean wasActive = false;

    private GyroController() {}

    public static void calibrate() {
        zeroX = GyroReceiver.getTiltX();
        zeroY = GyroReceiver.getTiltY();
    }

    public static void message(Minecraft mc, String text) {
        if (mc.player != null) mc.player.displayClientMessage(Component.literal(text), true);
    }

    public static void tick(Minecraft mc) {
        GyroConfig c = GyroConfig.INSTANCE;

        if (pendingOpen && mc.screen == null && mc.player != null) {
            pendingOpen = false;
            mc.setScreen(new GyroSettingsScreen(null));
            return;
        }
        while (GyroControlClient.MENU.consumeClick()) {
            if (mc.screen == null) pendingOpen = true;
        }
        while (GyroControlClient.ACTIVATE.consumeClick()) {
            if (c.activation == 2) {
                toggled = !toggled;
                message(mc, "Gyro: " + (toggled ? "AKTIF" : "MATI"));
            }
        }

        double[] g = GyroReceiver.consumeGyro();

        // Kalibrasi otomatis: saat data kemiringan pertama kali masuk
        boolean tf = GyroReceiver.tiltFresh();
        if (tf && !tiltWasFresh) calibrate();
        tiltWasFresh = tf;

        if (mc.player == null || mc.screen != null || !c.enabled) {
            smYaw = smPitch = 0;
            return;
        }
        boolean active = c.activation == 0
                || (c.activation == 1 && GyroControlClient.ACTIVATE.isDown())
                || (c.activation == 2 && toggled);
        if (!active) {
            smYaw = smPitch = 0;
            wasActive = false;
            return;
        }
        // Kalibrasi otomatis setiap kali gyro baru diaktifkan (tombol G)
        if (!wasActive && c.activation != 0) calibrate();
        wasActive = true;

        double yawRate = 0, pitchRate = 0; // derajat/detik, tanda mengikuti Minecraft

        if (g != null) {
            double sx = Math.toDegrees(g[0]);
            double sy = Math.toDegrees(g[1]);
            double sz = Math.toDegrees(g[2]);
            double yr = (c.yawAxis == 0) ? sy : sz;
            yawRate += deadzone(-yr, c.deadzone);
            pitchRate += deadzone(-sx, c.deadzone);
        }

        if (GyroReceiver.tiltFresh()) {
            double tx = GyroReceiver.getTiltX() - zeroX;
            double ty = GyroReceiver.getTiltY() - zeroY;
            yawRate += tiltRate(tx, c);
            pitchRate += tiltRate(ty, c);
        }

        if (c.invertX) yawRate = -yawRate;
        if (c.invertY) pitchRate = -pitchRate;
        yawRate *= c.sensX;
        pitchRate *= c.sensY;

        double alpha = 1.0 - c.smoothing;
        smYaw += (yawRate - smYaw) * alpha;
        smPitch += (pitchRate - smPitch) * alpha;

        final double dt = 0.05; // 1 tick
        double dYaw = smYaw * dt;
        double dPitch = smPitch * dt;
        if (dYaw != 0 || dPitch != 0) {
            // Entity.turn() mengalikan 0.15, jadi dibagi agar hasilnya derajat sebenarnya
            mc.player.turn(dYaw / 0.15, dPitch / 0.15);
        }
    }

    private static double deadzone(double v, double dz) {
        double a = Math.abs(v);
        if (a <= dz) return 0;
        return Math.signum(v) * (a - dz);
    }

    private static double tiltRate(double angleDeg, GyroConfig c) {
        return deadzone(angleDeg, c.tiltDeadzone) * c.tiltSens;
    }
}
GYRO_EOF
mkdir -p "$(dirname 'gyro-mod/src/main/java/com/gyrocontrol/GyroReceiver.java')"
cat > 'gyro-mod/src/main/java/com/gyrocontrol/GyroReceiver.java' <<'GYRO_EOF'
package com.gyrocontrol;

import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;

/**
 * Menerima paket UDP teks dari aplikasi Gyro Sender di localhost.
 *   "G,sx,sy,sz"  -> kecepatan sudut giroskop (rad/s) dalam koordinat layar
 *   "T,tiltX,tiltY" -> kemiringan HP dalam derajat (mode tanpa giroskop)
 */
public final class GyroReceiver {
    private static final Object LOCK = new Object();
    private static volatile DatagramSocket socket;
    private static volatile int generation = 0;
    private static volatile String error = "";

    private static double sumX, sumY, sumZ;
    private static int count;

    private static volatile float tiltX, tiltY;
    private static volatile long lastGyroMs, lastTiltMs;

    private GyroReceiver() {}

    public static void start(int port) {
        stop();
        final int gen = ++generation;
        error = "";
        Thread t = new Thread(() -> run(port, gen), "GyroControl-UDP");
        t.setDaemon(true);
        t.start();
    }

    public static void stop() {
        generation++;
        DatagramSocket s = socket;
        if (s != null) s.close();
        socket = null;
    }

    private static void run(int port, int gen) {
        try (DatagramSocket s = new DatagramSocket(null)) {
            s.setReuseAddress(true);
            s.bind(new InetSocketAddress(InetAddress.getLoopbackAddress(), port));
            socket = s;
            byte[] buf = new byte[256];
            DatagramPacket p = new DatagramPacket(buf, buf.length);
            while (gen == generation && !s.isClosed()) {
                p.setLength(buf.length);
                s.receive(p);
                handle(new String(p.getData(), 0, p.getLength(), StandardCharsets.UTF_8).trim());
            }
        } catch (Exception e) {
            if (gen == generation) error = String.valueOf(e.getMessage());
        }
    }

    private static void handle(String msg) {
        try {
            String[] a = msg.split(",");
            if (a.length == 4 && a[0].equals("G")) {
                double x = Double.parseDouble(a[1]);
                double y = Double.parseDouble(a[2]);
                double z = Double.parseDouble(a[3]);
                synchronized (LOCK) {
                    sumX += x; sumY += y; sumZ += z; count++;
                }
                lastGyroMs = System.currentTimeMillis();
            } else if (a.length == 3 && a[0].equals("T")) {
                tiltX = Float.parseFloat(a[1]);
                tiltY = Float.parseFloat(a[2]);
                lastTiltMs = System.currentTimeMillis();
            }
        } catch (NumberFormatException ignored) {
        }
    }

    /** Rata-rata kecepatan sudut (rad/s) sejak panggilan terakhir, atau null bila tidak ada data. */
    public static double[] consumeGyro() {
        synchronized (LOCK) {
            if (count == 0) return null;
            double[] r = {sumX / count, sumY / count, sumZ / count};
            sumX = sumY = sumZ = 0;
            count = 0;
            return r;
        }
    }

    public static boolean gyroFresh() { return System.currentTimeMillis() - lastGyroMs < 500; }
    public static boolean tiltFresh() { return System.currentTimeMillis() - lastTiltMs < 500; }
    public static boolean isReceiving() { return System.currentTimeMillis() - Math.max(lastGyroMs, lastTiltMs) < 1500; }
    public static float getTiltX() { return tiltX; }
    public static float getTiltY() { return tiltY; }
    public static String getError() { return error; }
}
GYRO_EOF
mkdir -p "$(dirname 'gyro-mod/src/main/java/com/gyrocontrol/GyroSettingsScreen.java')"
cat > 'gyro-mod/src/main/java/com/gyrocontrol/GyroSettingsScreen.java' <<'GYRO_EOF'
package com.gyrocontrol;

import net.minecraft.client.gui.GuiGraphics;
import net.minecraft.client.gui.components.AbstractSliderButton;
import net.minecraft.client.gui.components.AbstractWidget;
import net.minecraft.client.gui.components.Button;
import net.minecraft.client.gui.components.EditBox;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.network.chat.Component;

import java.util.ArrayList;
import java.util.List;
import java.util.function.DoubleConsumer;

public class GyroSettingsScreen extends Screen {
    private static final int PAGES = 2;
    private static int page = 0;

    private final Screen parent;
    private final GyroConfig c = GyroConfig.INSTANCE;
    private EditBox portBox;

    public GyroSettingsScreen(Screen parent) {
        super(Component.literal("Gyro Control - Setingan"));
        this.parent = parent;
    }

    @Override
    protected void init() {
        final int w = 150, h = 20, gap = 4, row = 24;
        int lx = this.width / 2 - w - gap / 2;
        int rx = this.width / 2 + gap / 2;
        int top = 30;
        portBox = null;

        List<AbstractWidget> ws = new ArrayList<>();

        if (page == 0) {
            ws.add(Button.builder(onOff("Gyro", c.enabled), b -> {
                c.enabled = !c.enabled;
                b.setMessage(onOff("Gyro", c.enabled));
            }).bounds(0, 0, w, h).build());

            ws.add(Button.builder(activationLabel(), b -> {
                c.activation = (c.activation + 1) % 3;
                b.setMessage(activationLabel());
            }).bounds(0, 0, w, h).build());

            ws.add(new Slider(w, h, "Sensitivitas X", 0.1, 5.0, c.sensX, "%.2f", v -> c.sensX = (float) v));
            ws.add(new Slider(w, h, "Sensitivitas Y", 0.1, 5.0, c.sensY, "%.2f", v -> c.sensY = (float) v));
            ws.add(new Slider(w, h, "Smoothing", 0.0, 0.9, c.smoothing, "%.2f", v -> c.smoothing = (float) v));
            ws.add(new Slider(w, h, "Deadzone (deg/s)", 0.0, 10.0, c.deadzone, "%.1f", v -> c.deadzone = (float) v));
        } else {
            ws.add(Button.builder(onOff("Invert X", c.invertX), b -> {
                c.invertX = !c.invertX;
                b.setMessage(onOff("Invert X", c.invertX));
            }).bounds(0, 0, w, h).build());

            ws.add(Button.builder(onOff("Invert Y", c.invertY), b -> {
                c.invertY = !c.invertY;
                b.setMessage(onOff("Invert Y", c.invertY));
            }).bounds(0, 0, w, h).build());

            ws.add(Button.builder(axisLabel(), b -> {
                c.yawAxis = (c.yawAxis + 1) % 2;
                b.setMessage(axisLabel());
            }).bounds(0, 0, w, h).build());

            ws.add(Button.builder(Component.literal("Kalibrasi posisi nol"), b -> GyroController.calibrate())
                    .bounds(0, 0, w, h).build());

            ws.add(new Slider(w, h, "Tilt: kecepatan", 0.2, 6.0, c.tiltSens, "%.2f", v -> c.tiltSens = (float) v));
            ws.add(new Slider(w, h, "Tilt: deadzone (deg)", 0.0, 15.0, c.tiltDeadzone, "%.1f", v -> c.tiltDeadzone = (float) v));

            portBox = new EditBox(this.font, 0, 0, w, h, Component.literal("Port UDP"));
            portBox.setFilter(s -> s.matches("\\d{0,5}"));
            portBox.setValue(String.valueOf(c.port));
            ws.add(portBox);
        }

        for (int i = 0; i < ws.size(); i++) {
            AbstractWidget wd = ws.get(i);
            wd.setX((i % 2 == 0) ? lx : rx);
            wd.setY(top + (i / 2) * row);
            this.addRenderableWidget(wd);
        }

        int by = this.height - 26;
        this.addRenderableWidget(Button.builder(
                Component.literal("Halaman " + (page + 1) + "/" + PAGES + " >"), b -> {
                    applyPort();
                    page = (page + 1) % PAGES;
                    this.rebuildWidgets();
                }).bounds(lx, by, w, h).build());
        this.addRenderableWidget(Button.builder(Component.literal("Selesai"), b -> this.onClose())
                .bounds(rx, by, w, h).build());
    }

    private Component onOff(String name, boolean v) {
        return Component.literal(name + ": " + (v ? "ON" : "OFF"));
    }

    private Component activationLabel() {
        String[] n = {"Selalu aktif", "Tahan tombol (G)", "Toggle tombol (G)"};
        return Component.literal("Aktivasi: " + n[c.activation]);
    }

    private Component axisLabel() {
        return Component.literal("Sumbu Yaw: " + (c.yawAxis == 0 ? "HP tegak" : "HP rebah"));
    }

    private void applyPort() {
        if (portBox == null) return;
        try {
            int p = Integer.parseInt(portBox.getValue());
            if (p >= 1024 && p <= 65535 && p != c.port) {
                c.port = p;
                GyroReceiver.start(p);
            }
        } catch (NumberFormatException ignored) {
        }
    }

    @Override
    public void render(GuiGraphics g, int mouseX, int mouseY, float delta) {
        super.render(g, mouseX, mouseY, delta);
        String t = this.title.getString();
        g.drawString(this.font, t, this.width / 2 - this.font.width(t) / 2, 10, 0xFFFFFFFF);

        boolean ok = GyroReceiver.isReceiving();
        String err = GyroReceiver.getError();
        String st = !err.isEmpty() ? "Port gagal dibuka: " + err
                : ok ? "Sensor: TERHUBUNG" : "Sensor: menunggu data dari Gyro Sender...";
        int col = !err.isEmpty() ? 0xFFFF5555 : ok ? 0xFF55FF55 : 0xFFFFFF55;
        g.drawString(this.font, st, this.width / 2 - this.font.width(st) / 2, this.height - 40, col);
    }

    @Override
    public void onClose() {
        applyPort();
        c.sanitize();
        c.save();
        this.minecraft.setScreen(parent);
    }

    private static class Slider extends AbstractSliderButton {
        private final String label, fmt;
        private final double min, max;
        private final DoubleConsumer setter;

        Slider(int w, int h, String label, double min, double max, double cur, String fmt, DoubleConsumer setter) {
            super(0, 0, w, h, Component.empty(), (cur - min) / (max - min));
            this.label = label;
            this.min = min;
            this.max = max;
            this.fmt = fmt;
            this.setter = setter;
            updateMessage();
        }

        private double val() {
            return min + this.value * (max - min);
        }

        @Override
        protected void updateMessage() {
            setMessage(Component.literal(label + ": " + String.format(fmt, val())));
        }

        @Override
        protected void applyValue() {
            setter.accept(val());
        }
    }
}
GYRO_EOF
mkdir -p "$(dirname 'gyro-mod/src/main/resources/assets/gyrocontrol/lang/en_us.json')"
cat > 'gyro-mod/src/main/resources/assets/gyrocontrol/lang/en_us.json' <<'GYRO_EOF'
{
  "key.gyrocontrol.activate": "Gyro: activate (hold / toggle)",
  "key.gyrocontrol.menu": "Gyro: open settings"
}
GYRO_EOF
mkdir -p "$(dirname 'gyro-mod/src/main/resources/assets/gyrocontrol/lang/id_id.json')"
cat > 'gyro-mod/src/main/resources/assets/gyrocontrol/lang/id_id.json' <<'GYRO_EOF'
{
  "key.gyrocontrol.activate": "Gyro: activate (hold / toggle)",
  "key.gyrocontrol.menu": "Gyro: open settings"
}
GYRO_EOF
mkdir -p "$(dirname 'gyro-mod/src/main/resources/fabric.mod.json')"
cat > 'gyro-mod/src/main/resources/fabric.mod.json' <<'GYRO_EOF'
{
  "schemaVersion": 1,
  "id": "gyrocontrol",
  "version": "${version}",
  "name": "Gyro Control",
  "description": "Kontrol kamera dengan gerakan HP (giroskop / kemiringan) lewat UDP localhost dari aplikasi Gyro Sender, dengan menu setingan.",
  "authors": ["Gyro Control"],
  "license": "MIT",
  "environment": "client",
  "entrypoints": {
    "client": ["com.gyrocontrol.GyroControlClient"]
  },
  "depends": {
    "fabricloader": ">=0.18.0",
    "minecraft": "~1.21.11",
    "java": ">=21",
    "fabric-api": "*"
  }
}
GYRO_EOF
mkdir -p "$(dirname 'sender-app/app/build.gradle.kts')"
cat > 'sender-app/app/build.gradle.kts' <<'GYRO_EOF'
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.gyrocontrol.sender"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.gyrocontrol.sender"
        minSdk = 26
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
}
GYRO_EOF
mkdir -p "$(dirname 'sender-app/app/src/main/AndroidManifest.xml')"
cat > 'sender-app/app/src/main/AndroidManifest.xml' <<'GYRO_EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_SPECIAL_USE" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-permission android:name="android.permission.HIGH_SAMPLING_RATE_SENSORS" />

    <application
        android:allowBackup="false"
        android:label="Gyro Sender"
        android:theme="@android:style/Theme.DeviceDefault">

        <activity
            android:name=".MainActivity"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <service
            android:name=".SensorService"
            android:exported="false"
            android:foregroundServiceType="specialUse">
            <property
                android:name="android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE"
                android:value="sensor_streaming_to_local_game_mod" />
        </service>
    </application>
</manifest>
GYRO_EOF
mkdir -p "$(dirname 'sender-app/app/src/main/java/com/gyrocontrol/sender/MainActivity.kt')"
cat > 'sender-app/app/src/main/java/com/gyrocontrol/sender/MainActivity.kt' <<'GYRO_EOF'
package com.gyrocontrol.sender

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.hardware.Sensor
import android.hardware.SensorManager
import android.os.Build
import android.os.Bundle
import android.text.InputType
import android.view.Gravity
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.TextView
import android.widget.Toast

class MainActivity : Activity() {

    private lateinit var prefs: SharedPreferences

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 33) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
        prefs = getSharedPreferences("gyro", Context.MODE_PRIVATE)

        val sm = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val hasGyro = sm.getDefaultSensor(Sensor.TYPE_GYROSCOPE) != null
        val hasAcc = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) != null

        val pad = (16 * resources.displayMetrics.density).toInt()
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad, pad, pad)
        }

        fun text(s: String, size: Float = 15f) = TextView(this).apply {
            this.text = s
            textSize = size
            setPadding(0, pad / 2, 0, pad / 2)
        }

        root.addView(text("Gyro Sender", 24f))
        root.addView(text(
            "Sensor di HP ini:\n" +
                "- Giroskop: " + (if (hasGyro) "ADA" else "TIDAK ADA") + "\n" +
                "- Accelerometer (kemiringan): " + (if (hasAcc) "ADA" else "TIDAK ADA")
        ))

        root.addView(text("Mode:"))
        val group = RadioGroup(this)
        val rbG = RadioButton(this).apply { text = "Giroskop (putar HP)"; id = 1; isEnabled = hasGyro }
        val rbT = RadioButton(this).apply { text = "Kemiringan (miringkan HP)"; id = 2; isEnabled = hasAcc }
        group.addView(rbG)
        group.addView(rbT)
        val saved = prefs.getString("mode", if (hasGyro) "G" else "T")
        group.check(if (saved == "G" && hasGyro) 1 else 2)
        root.addView(group)

        root.addView(text("Port UDP (samakan dengan setingan di mod):"))
        val portEdit = EditText(this).apply {
            inputType = InputType.TYPE_CLASS_NUMBER
            setText(prefs.getInt("port", 34567).toString())
        }
        root.addView(portEdit)

        val start = Button(this).apply { text = "MULAI KIRIM" }
        val stop = Button(this).apply { text = "BERHENTI" }
        root.addView(start)
        root.addView(stop)

        val status = text("", 14f).apply { gravity = Gravity.START }
        root.addView(status)
        root.addView(text(
            "Cara pakai: tekan MULAI KIRIM, lalu buka launcher Minecraft dan main seperti biasa. " +
                "Aplikasi ini harus tetap berjalan (ada notifikasi) selama bermain."
        ))

        start.setOnClickListener {
            val port = portEdit.text.toString().toIntOrNull()
            if (port == null || port < 1024 || port > 65535) {
                Toast.makeText(this, "Port harus 1024-65535", Toast.LENGTH_SHORT).show()
                return@setOnClickListener
            }
            val mode = if (group.checkedRadioButtonId == 1) "G" else "T"
            prefs.edit().putInt("port", port).putString("mode", mode).apply()
            val i = Intent(this, SensorService::class.java).putExtra("port", port).putExtra("mode", mode)
            startForegroundService(i)
            status.text = "Mengirim: mode $mode ke 127.0.0.1:$port"
        }
        stop.setOnClickListener {
            stopService(Intent(this, SensorService::class.java))
            status.text = "Berhenti."
        }

        setContentView(android.widget.ScrollView(this).apply { addView(root) })
    }
}
GYRO_EOF
mkdir -p "$(dirname 'sender-app/app/src/main/java/com/gyrocontrol/sender/SensorService.kt')"
cat > 'sender-app/app/src/main/java/com/gyrocontrol/sender/SensorService.kt' <<'GYRO_EOF'
package com.gyrocontrol.sender

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.view.Surface
import android.view.WindowManager
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import kotlin.math.asin
import kotlin.math.sqrt

class SensorService : Service(), SensorEventListener {

    private lateinit var sm: SensorManager
    private var thread: HandlerThread? = null
    private var socket: DatagramSocket? = null
    private val addr: InetAddress = InetAddress.getByName("127.0.0.1")
    private var port = 34567
    private var mode = "G" // G = giroskop, T = kemiringan (accelerometer)

    // low-pass untuk accelerometer
    private var ax = 0f
    private var ay = 0f
    private var az = 0f
    private var accInit = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        port = intent?.getIntExtra("port", 34567) ?: 34567
        mode = intent?.getStringExtra("mode") ?: "G"
        startAsForeground()
        startSensors()
        return START_NOT_STICKY
    }

    private fun startAsForeground() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.createNotificationChannel(
            NotificationChannel("gyro", "Gyro Sender", NotificationManager.IMPORTANCE_LOW)
        )
        val n = Notification.Builder(this, "gyro")
            .setContentTitle("Gyro Sender aktif")
            .setContentText("Mengirim sensor ke Minecraft (port $port, mode $mode)")
            .setSmallIcon(android.R.drawable.ic_menu_compass)
            .setOngoing(true)
            .build()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(1, n)
        }
    }

    private fun startSensors() {
        stopSensors()
        sm = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val t = HandlerThread("gyro-sender").also { it.start() }
        thread = t
        val h = Handler(t.looper)
        val type = if (mode == "G") Sensor.TYPE_GYROSCOPE else Sensor.TYPE_ACCELEROMETER
        val s = sm.getDefaultSensor(type)
        if (s == null) {
            stopSelf()
            return
        }
        h.post { socket = DatagramSocket() }
        sm.registerListener(this, s, SensorManager.SENSOR_DELAY_GAME, h)
    }

    private fun stopSensors() {
        if (::sm.isInitialized) sm.unregisterListener(this)
        thread?.quitSafely()
        thread = null
        socket?.close()
        socket = null
        accInit = false
    }

    @Suppress("DEPRECATION")
    private fun rotation(): Int =
        (getSystemService(Context.WINDOW_SERVICE) as WindowManager).defaultDisplay.rotation

    /** Ubah sumbu perangkat menjadi sumbu layar (x kanan, y atas, z keluar layar). */
    private fun remap(x: Float, y: Float): Pair<Float, Float> = when (rotation()) {
        Surface.ROTATION_90 -> Pair(y, -x)
        Surface.ROTATION_180 -> Pair(-x, -y)
        Surface.ROTATION_270 -> Pair(-y, x)
        else -> Pair(x, y)
    }

    override fun onSensorChanged(e: SensorEvent) {
        val sock = socket ?: return
        val msg: String
        if (e.sensor.type == Sensor.TYPE_GYROSCOPE) {
            val (sx, sy) = remap(e.values[0], e.values[1])
            msg = "G,$sx,$sy,${e.values[2]}"
        } else if (e.sensor.type == Sensor.TYPE_ACCELEROMETER) {
            val (rx, ry) = remap(e.values[0], e.values[1])
            val rz = e.values[2]
            if (!accInit) { ax = rx; ay = ry; az = rz; accInit = true }
            val a = 0.2f
            ax += a * (rx - ax); ay += a * (ry - ay); az += a * (rz - az)
            val n = sqrt(ax * ax + ay * ay + az * az)
            if (n < 1f) return
            // + saat HP dimiringkan ke kanan; + saat bagian atas HP condong ke belakang
            val tiltX = Math.toDegrees(-asin((ax / n).toDouble().coerceIn(-1.0, 1.0))).toFloat()
            val tiltY = Math.toDegrees(asin((az / n).toDouble().coerceIn(-1.0, 1.0))).toFloat()
            msg = "T,$tiltX,$tiltY"
        } else return
        try {
            val b = msg.toByteArray()
            sock.send(DatagramPacket(b, b.size, addr, port))
        } catch (_: Exception) {
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    override fun onDestroy() {
        stopSensors()
        super.onDestroy()
    }
}
GYRO_EOF
mkdir -p "$(dirname 'sender-app/build.gradle.kts')"
cat > 'sender-app/build.gradle.kts' <<'GYRO_EOF'
plugins {
    id("com.android.application") version "8.7.3" apply false
    id("org.jetbrains.kotlin.android") version "2.0.21" apply false
}
GYRO_EOF
mkdir -p "$(dirname 'sender-app/gradle.properties')"
cat > 'sender-app/gradle.properties' <<'GYRO_EOF'
org.gradle.jvmargs=-Xmx2g
android.nonTransitiveRClass=true
GYRO_EOF
mkdir -p "$(dirname 'sender-app/settings.gradle.kts')"
cat > 'sender-app/settings.gradle.kts' <<'GYRO_EOF'
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "GyroSender"
include(":app")
GYRO_EOF
echo "Selesai."
