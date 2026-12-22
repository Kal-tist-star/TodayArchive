package com.todayarchive.app;
import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.os.Build;
import java.util.Calendar;

/** An opt-in, one-shot local reminder for a confirmed agreement. No AI/network in background. */
public final class XingliReminderReceiver extends BroadcastReceiver {
    private static final String CHANNEL="todayarchive.xingli", PREFS="xingli_reminder", END="at";
    private static final int REQUEST=2791, NOTICE=2792;
    private static PendingIntent pending(Context ctx,int flags,long at){
        Intent i=new Intent(ctx,XingliReminderReceiver.class).setAction("com.todayarchive.app.XINGLI_REMINDER").putExtra(END,at);
        return PendingIntent.getBroadcast(ctx,REQUEST,i,flags|PendingIntent.FLAG_IMMUTABLE);
    }
    static boolean schedule(Context ctx,long at){
        long now=System.currentTimeMillis();
        if(at<=now||at>now+48L*60L*60L*1000L)return false;
        if(Build.VERSION.SDK_INT>=33&&ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED)return false;
        NotificationManager nm=(NotificationManager)ctx.getSystemService(Context.NOTIFICATION_SERVICE);
        AlarmManager alarms=(AlarmManager)ctx.getSystemService(Context.ALARM_SERVICE);
        if(nm==null||!nm.areNotificationsEnabled()||alarms==null)return false;
        try{
            if(Build.VERSION.SDK_INT>=26){nm.createNotificationChannel(new NotificationChannel(CHANNEL,"星璃陪伴提醒",NotificationManager.IMPORTANCE_DEFAULT));if(nm.getNotificationChannel(CHANNEL).getImportance()==NotificationManager.IMPORTANCE_NONE)return false;}
            if(!ctx.getSharedPreferences(PREFS,Context.MODE_PRIVATE).edit().putLong(END,at).commit())return false;
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,pending(ctx,PendingIntent.FLAG_UPDATE_CURRENT,at));return true;
        }catch(Exception e){cancel(ctx);return false;}
    }
    static void cancel(Context ctx){
        ctx.getSharedPreferences(PREFS,Context.MODE_PRIVATE).edit().remove(END).commit();
        AlarmManager a=(AlarmManager)ctx.getSystemService(Context.ALARM_SERVICE);
        PendingIntent p=pending(ctx,PendingIntent.FLAG_NO_CREATE,0);if(a!=null&&p!=null){a.cancel(p);p.cancel();}
        NotificationManager nm=(NotificationManager)ctx.getSystemService(Context.NOTIFICATION_SERVICE);if(nm!=null)nm.cancel(NOTICE);
    }
    @Override public void onReceive(Context ctx,Intent intent){
        if(!"com.todayarchive.app.XINGLI_REMINDER".equals(intent.getAction()))return;
        long at=intent.getLongExtra(END,0),now=System.currentTimeMillis();
        SharedPreferences prefs=ctx.getSharedPreferences(PREFS,Context.MODE_PRIVATE);
        if(at==0||at!=prefs.getLong(END,0)||at>now)return;
        prefs.edit().remove(END).commit();
        Calendar c=Calendar.getInstance();int hour=c.get(Calendar.HOUR_OF_DAY);
        if(hour<9||hour>=21||now-at>8L*60L*60L*1000L)return; // skip late/quiet-hour deliveries
        if(Build.VERSION.SDK_INT>=33&&ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED)return;
        NotificationManager nm=(NotificationManager)ctx.getSystemService(Context.NOTIFICATION_SERVICE);
        if(nm==null||!nm.areNotificationsEnabled())return;
        Intent open=new Intent(ctx,MainActivity.class).setFlags(Intent.FLAG_ACTIVITY_NEW_TASK|Intent.FLAG_ACTIVITY_CLEAR_TOP|Intent.FLAG_ACTIVITY_SINGLE_TOP);
        PendingIntent click=PendingIntent.getActivity(ctx,NOTICE,open,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
        Notification.Builder n=Build.VERSION.SDK_INT>=26?new Notification.Builder(ctx,CHANNEL):new Notification.Builder(ctx);
        n.setContentTitle("星璃 · 小屋便签").setContentText("有件上次约好的事，想起来的话随时来小屋坐坐。").setSmallIcon(ctx.getApplicationInfo().icon).setContentIntent(click).setAutoCancel(true).setVisibility(Notification.VISIBILITY_PRIVATE);
        if(Build.VERSION.SDK_INT<26)n.setDefaults(Notification.DEFAULT_ALL);
        try{nm.notify(NOTICE,n.build());}catch(SecurityException ignored){}
    }
}