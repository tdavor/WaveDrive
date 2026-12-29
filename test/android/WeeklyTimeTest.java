package com.wavedrive.wavedrive;

import java.util.Calendar;
import java.util.TimeZone;
import java.time.LocalDateTime;
import java.time.ZoneId;

public class WeeklyTimeTest {
    static void check(String start, int minute, int days, String expected) {
        ZoneId zone = ZoneId.of("Europe/Stockholm");
        Calendar c = Calendar.getInstance(TimeZone.getTimeZone(zone));
        c.setTimeInMillis(LocalDateTime.parse(start).atZone(zone).toInstant().toEpochMilli());
        long due = WeeklyTime.next(c, minute, days);
        long want = LocalDateTime.parse(expected).atZone(zone).toInstant().toEpochMilli();
        if (due != want) throw new AssertionError(start + " " + due + " != " + want);
    }
    public static void main(String[] args) {
        check("2026-12-28T05:59",360,1,"2026-12-28T06:00");
        check("2026-12-28T06:00",360,1,"2027-01-04T06:00");
        check("2026-12-31T23:59",0,127,"2027-01-01T00:00");
        check("2026-12-25T18:00",360,31,"2026-12-28T06:00");
        check("2026-12-26T23:01",1380,64,"2026-12-27T23:00");
        check("2026-03-22T04:00",150,64,"2026-04-05T02:30");
        check("2026-10-24T23:50",420,127,"2026-10-25T07:00");
        for (int[] invalid : new int[][]{{-1,1},{1440,1},{60,0},{60,128}}) {
            try { WeeklyTime.next(Calendar.getInstance(),invalid[0],invalid[1]); throw new AssertionError(); }
            catch (IllegalArgumentException expected) { }
        }
        System.out.println("11 weekly schedule checks passed");
    }
}
