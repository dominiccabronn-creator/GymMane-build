package com.gymmane.app;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;

/** Decode Verity Sense default optical and acceleration frames into local export rows. */
final class PolarFrame {
    private static int signed(int value, int bits) {
        return value << (32 - bits) >> (32 - bits);
    }

    interface Sink { void sample(long frameTime, int index, int[] values); }

    static void decode(byte[] packet, int type, float factor, Sink sink) {
        if (packet.length < 10 || packet[0] != type) throw new IllegalArgumentException("Invalid PMD header");
        ByteBuffer b = ByteBuffer.wrap(packet).order(ByteOrder.LITTLE_ENDIAN);
        b.get();
        long time = b.getLong();
        int flags = b.get() & 255;
        boolean delta = (flags & 128) != 0;
        int format = flags & 127;
        if (type == 3 && flags == 0) {
            if (b.remaining() % 6 != 0) throw new IllegalArgumentException("Truncated PPI");
            for (int i = 0; b.hasRemaining(); i++) {
                int bpm = b.get() & 255;
                int interval = b.getShort() & 65535;
                int error = b.getShort() & 65535;
                sink.sample(time, i, new int[]{interval, error, bpm, b.get() & 255});
            }
            return;
        }
        if (!(type == 1 && format == 0 || type == 2 && format <= (delta ? 1 : 2))) {
            throw new IllegalArgumentException("Unsupported PMD frame " + flags);
        }
        int channels = type == 1 ? 4 : 3;
        int bytes = type == 1 ? 3 : delta ? 2 : 1 + format;
        int[] values = new int[channels];
        int count = 0;
        do {
            for (int c = 0; c < channels; c++) {
                int raw = 0;
                for (int i = 0; i < bytes; i++) raw |= (b.get() & 255) << (8 * i);
                values[c] = signed(raw, 8 * bytes);
            }
            emit(sink, time, count++, values, delta ? factor * (type == 2 && format == 0 ? 1000 : 1) : 1);
        } while (!delta && b.hasRemaining());
        while (b.hasRemaining()) {
            int bits = b.get() & 255;
            int samples = b.get() & 255;
            if (bits > 24) throw new IllegalArgumentException("Unsupported delta width");
            int offset = b.position();
            int bit = 0;
            for (int s = 0; s < samples; s++) {
                for (int c = 0; c < channels; c++) {
                    int d = 0;
                    for (int i = 0; i < bits; i++, bit++) d |= ((b.get(offset + bit / 8) >> (bit % 8)) & 1) << i;
                    if (bits > 0) values[c] += signed(d, bits);
                }
                emit(sink, time, count++, values, factor * (type == 2 && format == 0 ? 1000 : 1));
            }
            b.position(offset + (bit + 7) / 8);
        }
    }

    private static void emit(Sink sink, long time, int index, int[] values, float factor) {
        int[] scaled = new int[values.length];
        for (int i = 0; i < values.length; i++) scaled[i] = Math.round(values[i] * factor);
        sink.sample(time, index, scaled);
    }
}
