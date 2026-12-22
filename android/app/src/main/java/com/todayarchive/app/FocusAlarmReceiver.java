package com.todayarchive.app;
import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.os.Build;

/** Opt-in, inexact focus alarm. No exact-alarm or storage permissions. */
public final class FocusAlarmReceiver extends BroadcastReceiver {
    private static final String CHANNEL="todayarchive.focus", PREFS="focus_reminder", END="end";
    private static final int REQUEST=2781, NOTICE=2782;
    private static PendingIntent pending(Context ctx,int flags,long end){
        Intent i=new Intent(ctx,FocusAlarmReceiver.class).setAction("com.todayarchive.app.FOCUS_DONE").putExtra(END,end);
        return PendingIntent.getBroadcast(ctx,REQUEST,i,flags|PendingIntent.FLAG_IMMUTABLE);
    }
    static boolean schedule(Context ctx,long end){
        if(end<=System.currentTimeMillis())return false;
        if(Build.VERSION.SDK_INT>=33&&ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED)return false;
        NotificationManager nm=(NotificationManager)ctx.getSystemService(Context.NOTIFICATION_SERVICE);
        if(nm==null||!nm.areNotificationsEnabled())return false;
        AlarmManager alarms=(AlarmManager)ctx.getSystemService(Context.ALARM_SERVICE);if(alarms==null)return false;
        try{
            if(Build.VERSION.SDK_INT>=26){nm.createNotificationChannel(new NotificationChannel(CHANNEL,"专注结束提醒",NotificationManager.IMPORTANCE_DEFAULT));if(nm.getNotificationChannel(CHANNEL).getImportance()==NotificationManager.IMPORTANCE_NONE)return false;}
            if(!ctx.getSharedPreferences(PREFS,Context.MODE_PRIVATE).edit().putLong(END,end).commit())return false;
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,end,pending(ctx,PendingIntent.FLAG_UPDATE_CURRENT,end));return true;
        }catch(Exception e){cancel(ctx);return false;}
    }
    static void cancel(Context ctx){
        ctx.getSharedPreferences(PREFS,Context.MODE_PRIVATE).edit().remove(END).commit();
        AlarmManager alarms=(AlarmManager)ctx.getSystemService(Context.ALARM_SERVICE);
        PendingIntent p=pending(ctx,PendingIntent.FLAG_NO_CREATE,0);
        if(alarms!=null&&p!=null){alarms.cancel(p);p.cancel();}
        NotificationManager nm=(NotificationManager)ctx.getSystemService(Context.NOTIFICATION_SERVICE);if(nm!=null)nm.cancel(NOTICE);
    }
    @Override public void onReceive(Context ctx,Intent intent){
        if(!"com.todayarchive.app.FOCUS_DONE".equals(intent.getAction()))return;
        long end=intent.getLongExtra(END,0);
        android.content.SharedPreferences prefs=ctx.getSharedPreferences(PREFS,Context.MODE_PRIVATE);
        if(end==0||end!=prefs.getLong(END,0)||end>System.currentTimeMillis())return;
        prefs.edit().remove(END).commit();
        if(Build.VERSION.SDK_INT>=33&&ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED)return;
        NotificationManager nm=(NotificationManager)ctx.getSystemService(Context.NOTIFICATION_SERVICE);if(nm==null||!nm.areNotificationsEnabled())return;
        Intent open=new Intent(ctx,MainActivity.class).setFlags(Intent.FLAG_ACTIVITY_NEW_TASK|Intent.FLAG_ACTIVITY_CLEAR_TOP|Intent.FLAG_ACTIVITY_SINGLE_TOP);
        PendingIntent click=PendingIntent.getActivity(ctx,NOTICE,open,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
        Notification.Builder n=Build.VERSION.SDK_INT>=26?new Notification.Builder(ctx,CHANNEL):new Notification.Builder(ctx);
        n.setContentTitle("星璃 · 专注结束").setContentText("辛苦啦，休息一小会儿吧。").setSmallIcon(ctx.getApplicationInfo().icon).setContentIntent(click).setAutoCancel(true).setVisibility(Notification.VISIBILITY_PRIVATE);
        if(Build.VERSION.SDK_INT<26)n.setDefaults(Notification.DEFAULT_ALL);
        try{nm.notify(NOTICE,n.build());}catch(SecurityException ignored){}
    }
}
