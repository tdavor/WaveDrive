package com.wavedrive.wavedrive;

import java.util.Calendar;

// Monday = bit 0. Keep the requested wall time across local DST changes.
public final class WeeklyTime {
    public static long next(Calendar now, int minute, int days) {
        if (minute < 0 || minute >= 1440 || days < 1 || days > 127)
            throw new IllegalArgumentException("Invalid weekly event");
        for (int i = 0; i <= 14; i++) {
            Calendar date = (Calendar) now.clone();
            date.add(Calendar.DAY_OF_MONTH, i);
            int day = (date.get(Calendar.DAY_OF_WEEK) + 5) % 7;
            if ((days & (1 << day)) == 0) continue;
            date.set(Calendar.HOUR_OF_DAY, minute / 60);
            date.set(Calendar.MINUTE, minute % 60);
            date.set(Calendar.SECOND, 0);
            date.set(Calendar.MILLISECOND, 0);
            // Skip a nonexistent spring-forward time.
            if (date.get(Calendar.HOUR_OF_DAY) == minute / 60 && date.after(now))
                return date.getTimeInMillis();
        }
        throw new IllegalStateException("No upcoming event");
    }
}
