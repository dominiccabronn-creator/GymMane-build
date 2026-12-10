package com.gymmane.app;

import java.util.ArrayList;
import java.util.Arrays;

public class PolarFrameTest {
    static void check(byte[] frame, int type, float factor, int[][] expected) {
        ArrayList<int[]> rows = new ArrayList<>();
        PolarFrame.decode(frame, type, factor, (t, i, v) -> {
            if (t != 1 || i != rows.size()) throw new AssertionError();
            rows.add(v);
        });
        if (!Arrays.deepEquals(rows.toArray(), expected)) throw new AssertionError();
    }
    public static void main(String[] args) {
        check(new byte[]{3,1,0,0,0,0,0,0,0,0,75,32,3,7,0,6},3,1,new int[][]{{800,7,75,6}});
        check(new byte[]{1,1,0,0,0,0,0,0,0,0, -1,-1,-1, 0,1,0, 0,0,1, 0,0,0},1,1,new int[][]{{-1,256,65536,0}});
        check(new byte[]{2,1,0,0,0,0,0,0,0,(byte)129, 1,0, -1,-1, 0,0, 2,1,13},2,2,new int[][]{{2,-2,0},{4,-4,0}});
        try {
            check(new byte[]{3,1,0,0,0,0,0,0,0,0,1},3,1,new int[0][]);
            throw new AssertionError("Truncated packet accepted");
        } catch (IllegalArgumentException expected) {}
        System.out.println("Polar frame fixtures passed");
    }
}
