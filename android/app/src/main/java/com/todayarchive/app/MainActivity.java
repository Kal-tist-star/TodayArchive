package com.todayarchive.app;

import android.app.Activity;
import android.app.AlarmManager;
import android.app.PendingIntent;
import android.Manifest;
import android.content.pm.PackageManager;
import android.os.Build;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.net.Uri;
import android.os.Bundle;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.AtomicFile;
import android.util.Base64;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.webkit.WebSettings;
import java.io.*;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.Arrays;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;
import javax.net.ssl.HttpsURLConnection;
import org.json.JSONArray;
import org.json.JSONObject;

public class MainActivity extends Activity {
    private static final String ENTRY = "file:///android_asset/index.html";
    private static final String KEY_ALIAS = "todayarchive.aes.v1";
    private static final int MAX_STATE_BYTES = 32 * 1024 * 1024;
    private static final int PHOTO_REQ = 33, EXPORT_REQ = 34, PORTABLE_EXPORT_REQ = 35, PORTABLE_IMPORT_REQ = 36, NOTIFICATION_PERMISSION_REQ = 37;
    private static final byte[] AAD_PREFIX = "TodayArchive-v1/".getBytes(StandardCharsets.UTF_8);
    private WebView web;
    private final ExecutorService worker = Executors.newSingleThreadExecutor();
    private final ExecutorService aiWorker = Executors.newSingleThreadExecutor();
    private final Object aiLock = new Object();
    private AiJob currentAi;
    private char[] portablePassword;
    private long pendingFocusEnd;
    private String portableAction;
    private String photoToken, exportText;
    private volatile boolean destroying;
    private final Object diskLock = new Object();
    private static final String[] FILES = {"archive.vault", "backup.vault", "ai.vault"};

    @Override public void onCreate(Bundle saved) {
        super.onCreate(saved);
        getWindow().setStatusBarColor(0xfff3e6ce);
        getWindow().setNavigationBarColor(0xfffaf0dd);
        web = new WebView(this);
        web.setBackgroundColor(0xfffaf0dd);
        WebSettings ws = web.getSettings();
        ws.setJavaScriptEnabled(true);
        ws.setDomStorageEnabled(false); // native encrypted state is the only production store
        ws.setAllowContentAccess(false);
        ws.setAllowFileAccess(false); // android_asset special URL remains accessible
        ws.setAllowFileAccessFromFileURLs(false);
        ws.setAllowUniversalAccessFromFileURLs(false);
        ws.setBlockNetworkLoads(true);
        ws.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        ws.setSupportMultipleWindows(false);
        ws.setJavaScriptCanOpenWindowsAutomatically(false);
        web.setWebChromeClient(new android.webkit.WebChromeClient());
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest req) {
                return !ENTRY.equals(req.getUrl().toString());
            }
            @Override public boolean shouldOverrideUrlLoading(WebView view, String url) {
                return !ENTRY.equals(url);
            }
            @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
                String u=r.getUrl().toString();
                if(u.startsWith("file:///android_asset/") || u.startsWith("data:image/")) return null;
                return new WebResourceResponse("text/plain","UTF-8",new ByteArrayInputStream(new byte[0]));
            }
        });
        WebView.setWebContentsDebuggingEnabled(false);
        web.addJavascriptInterface(new Bridge(), "ArchiveNative");
        setContentView(web);
        web.loadUrl(ENTRY);
    }

    private SecretKey keyLocked() throws Exception {
        KeyStore ks = KeyStore.getInstance("AndroidKeyStore");
        ks.load(null);
        if (!ks.containsAlias(KEY_ALIAS)) {
            for(String n: FILES) if(new File(getFilesDir(),n).exists() || new File(getFilesDir(),n+".bak").exists())
                throw new IOException("加密密钥缺失，不能覆盖原档案");
            KeyGenerator gen=KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore");
            gen.init(new KeyGenParameterSpec.Builder(KEY_ALIAS,KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT)
                .setKeySize(256).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).setRandomizedEncryptionRequired(true).build());
            gen.generateKey();
        }
        return (SecretKey)ks.getKey(KEY_ALIAS,null);
    }
    private AtomicFile store(String n){ return new AtomicFile(new File(getFilesDir(),n)); }
    private void aad(Cipher c,String n) { c.updateAAD(AAD_PREFIX); c.updateAAD(n.getBytes(StandardCharsets.UTF_8)); }
    private String readVault(String name) throws Exception {
        synchronized(diskLock) {
            AtomicFile f=store(name);
            if(!f.getBaseFile().exists() && !new File(getFilesDir(),name+".bak").exists()) return "";
            byte[] raw;
            try (InputStream in=f.openRead()) { raw=readLimited(in,MAX_STATE_BYTES+100); }
            if(raw.length<30 || raw[0]!=1 || raw[1]!=12)throw new IOException("本地加密文件格式错误");
            byte[] iv=new byte[12];
            System.arraycopy(raw,2,iv,0,12);
            Cipher cipher=Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.DECRYPT_MODE,keyLocked(),new GCMParameterSpec(128,iv));aad(cipher,name);
            return new String(cipher.doFinal(raw,14,raw.length-14),StandardCharsets.UTF_8);
        }
    }
    private void writeVault(String name,String value) throws Exception {
        synchronized(diskLock){
            byte[] bytes=value.getBytes(StandardCharsets.UTF_8);
            if(bytes.length>MAX_STATE_BYTES) throw new IOException("本机档案容量已达 32 MB，请精简图片或导出后整理");
            Cipher cipher=Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.ENCRYPT_MODE,keyLocked());aad(cipher,name);
            byte[] iv=cipher.getIV(),ct=cipher.doFinal(bytes);
            if(iv.length!=12)throw new IOException("加密参数异常");
            AtomicFile f=store(name);FileOutputStream out=null;
            try {out=f.startWrite();out.write(1);out.write(iv.length);out.write(iv);out.write(ct);f.finishWrite(out);}
            catch(Exception e){if(out!=null)f.failWrite(out);throw e;}
        }
    }
    private static byte[] readLimited(InputStream in,int limit)throws IOException{
        ByteArrayOutputStream out=new ByteArrayOutputStream();byte[] buf=new byte[8192];int n,total=0;
        while((n=in.read(buf))!=-1){total+=n;if(total>limit)throw new IOException("数据大小超出限制");out.write(buf,0,n);}
        return out.toByteArray();
    }
    private String envelope(boolean ok,String value){
        try{return new JSONObject().put("ok",ok).put(ok?"value":"error",value==null?"":value).toString();}
        catch(Exception e){return "{\"ok\":false,\"error\":\"数据返回失败\"}";}
    }
    private void js(String method,String... args){
        if(destroying)return;
        StringBuilder call=new StringBuilder("window.").append(method).append("(");
        for(int i=0;i<args.length;i++){if(i>0)call.append(",");call.append(JSONObject.quote(args[i]==null?"":args[i]));}
        call.append(")");
        runOnUiThread(new Runnable(){public void run(){if(!destroying && ENTRY.equals(web.getUrl()))web.evaluateJavascript(call.toString(),null);}});
    }

    private void backupResult(String action, boolean ok, String message) {
        runOnUiThread(new Runnable(){public void run(){
            if (!destroying && ENTRY.equals(web.getUrl())) web.evaluateJavascript(
                "window.receiveNativeBackup&&window.receiveNativeBackup("+JSONObject.quote(action)+","+ok+","+JSONObject.quote(message)+")", null);
        }});
    }
    private void startPortable(String action,String password) {
        if(password==null||password.length()<8||password.length()>128){backupResult(action,false,"备份密码须为 8–128 个字符");return;}
        runOnUiThread(new Runnable(){public void run(){
            if(portablePassword!=null||portableAction!=null){backupResult(action,false,"已有备份操作进行中");return;}
            portablePassword=password.toCharArray();portableAction=action;
            Intent pick = new Intent(action.equals("export")?Intent.ACTION_CREATE_DOCUMENT:Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE);
            pick.setType(action.equals("export")?"application/octet-stream":"*/*");
            if(action.equals("export"))pick.putExtra(Intent.EXTRA_TITLE,"TodayArchive-"+new java.text.SimpleDateFormat("yyyyMMdd-HHmmss", java.util.Locale.ROOT).format(new java.util.Date())+".ta-backup");
            try{startActivityForResult(pick,action.equals("export")?PORTABLE_EXPORT_REQ:PORTABLE_IMPORT_REQ);}
            catch(Exception e){Arrays.fill(portablePassword,'\0');portablePassword=null;portableAction=null;backupResult(action,false,"无法打开文件选择器");}
        }});
    }
    private void handlePortableResult(int result, Intent data) {
        char[] password=portablePassword;String action=portableAction;
        portablePassword=null;
        if(action==null||password==null){portableAction=null;return;}
        if(result!=RESULT_OK||data==null||data.getData()==null){Arrays.fill(password,'\0');portableAction=null;backupResult(action,false,"已取消");return;}
        final Uri uri=data.getData();
        worker.execute(new Runnable(){public void run(){
            boolean ok=false;String message="";
            try{
                if(action.equals("export")){
                    String state=readVault("archive.vault");
                    if(state.isEmpty())throw new IOException("尚无可备份档案");
                    byte[] encrypted=PortableBackupCrypto.encrypt(PortableArchiveState.sanitize(state).getBytes(StandardCharsets.UTF_8),password);
                    try(OutputStream out=getContentResolver().openOutputStream(uri,"wt")){
                        if(out==null)throw new IOException("无法写入所选位置");
                        out.write(encrypted);out.flush();
                    }
                }else{
                    byte[] encrypted;
                    try(InputStream in=getContentResolver().openInputStream(uri)){
                        if(in==null)throw new IOException("无法读取备份");
                        encrypted=readLimited(in,MAX_STATE_BYTES+100);
                    }
                    byte[] decrypted=PortableBackupCrypto.decrypt(encrypted,password);
                    String state;
                    try{state=PortableArchiveState.sanitize(new String(decrypted,StandardCharsets.UTF_8));}
                    finally{Arrays.fill(decrypted,(byte)0);}
                    // Existing Keystore and authenticated atomic replacement, never restore another device key.
                    writeVault("archive.vault",state);
                    runOnUiThread(new Runnable(){public void run(){pendingFocusEnd=0;FocusAlarmReceiver.cancel(MainActivity.this);pendingXingliAt=0;XingliReminderReceiver.cancel(MainActivity.this);}});
                }
                ok=true;
            }catch(Exception e){
                message=action.equals("import")?"备份恢复失败：文件格式、密码或存储异常，原档案未覆盖":"导出失败，请检查可用空间和文件位置";
            }finally{Arrays.fill(password,'\0');}
            final boolean success=ok;final String msg=message;
            runOnUiThread(new Runnable(){public void run(){portableAction=null;backupResult(action,success,msg);}});
        }});
    }
    private void requestFocus(long end){
        if(end<=System.currentTimeMillis()||end>System.currentTimeMillis()+24L*60*60*1000){return;}
        pendingFocusEnd=end;
        if(Build.VERSION.SDK_INT>=33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED){
            requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS},NOTIFICATION_PERMISSION_REQ);return;
        }
        if(!FocusAlarmReceiver.schedule(this,end))js("receiveFocusNotificationStatus","系统通知已关闭，无法设置专注提醒");
    }
    private static final int XINGLI_PERMISSION_REQ=2819;
    private long pendingXingliAt=0;
    private void requestXingli(long at){
        if(at<=System.currentTimeMillis()||at>System.currentTimeMillis()+48L*3600000L)return;
        pendingXingliAt=at;
        // Never request a system permission during startup or automatic scheduling.
        if(Build.VERSION.SDK_INT>=33&&checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED)return;
        if(!XingliReminderReceiver.schedule(this,at))js("receiveXingliNotificationStatus","系统通知已关闭，无法提醒");
    }
    private void enableXingliNotifications(){
        if(Build.VERSION.SDK_INT>=33&&checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED)
            requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS},XINGLI_PERMISSION_REQ);
    }
    @Override public void onRequestPermissionsResult(int request,String[] permissions,int[] results){
        super.onRequestPermissionsResult(request,permissions,results);
        if(request==XINGLI_PERMISSION_REQ){
            if(results.length>0&&results[0]==PackageManager.PERMISSION_GRANTED){
                if(pendingXingliAt>System.currentTimeMillis()&&!XingliReminderReceiver.schedule(this,pendingXingliAt))js("receiveXingliNotificationStatus","系统通知已关闭");
            }else{pendingXingliAt=0;XingliReminderReceiver.cancel(this);js("receiveXingliNotificationStatus","通知权限未开启，仍可在小屋聊天");}
        }
        if(request==NOTIFICATION_PERMISSION_REQ && pendingFocusEnd>System.currentTimeMillis()){
            if(results.length>0&&results[0]==PackageManager.PERMISSION_GRANTED){
                if(!FocusAlarmReceiver.schedule(this,pendingFocusEnd))js("receiveFocusNotificationStatus","系统通知已关闭");
            }else{pendingFocusEnd=0;FocusAlarmReceiver.cancel(this);js("receiveFocusNotificationStatus","通知权限未开启，专注计时仍可使用");}
        }
    }

    private final class Bridge {
        @JavascriptInterface public String loadState(){try{return envelope(true,readVault("archive.vault"));}
            catch(Exception e){return envelope(false,"无法解密本机档案；为保护原数据，已停止使用。请勿卸载或清除数据。");}}
        @JavascriptInterface public String saveState(String json){
            try{new JSONObject(json);writeVault("archive.vault",json);return envelope(true,"");}
            catch(Exception e){return envelope(false,e instanceof IOException?e.getMessage():"无法安全写入本机档案");}
        }
        @JavascriptInterface public String createBackup(){
            try{String state=readVault("archive.vault");if(state.isEmpty())throw new IOException("尚无可备份档案");
                writeVault("backup.vault",state);return envelope(true,"");}
            catch(Exception e){return envelope(false,"加密备份失败");}
        }
        @JavascriptInterface public String restoreBackup(){
            try{String state=readVault("backup.vault");if(state.isEmpty())return envelope(false,"没有可恢复的本机备份");
                JSONObject restored=new JSONObject(state);restored.put("aiConsent","");JSONObject x=restored.optJSONObject("xingli");if(x!=null){x.put("notify",false);x.put("reminderAt",0);x.put("reminderId","");}state=restored.toString();writeVault("archive.vault",state);runOnUiThread(new Runnable(){public void run(){pendingXingliAt=0;XingliReminderReceiver.cancel(MainActivity.this);}});return envelope(true,state);}
            catch(Exception e){return envelope(false,"恢复失败，原档案未覆盖");}
        }
        @JavascriptInterface public String aiConfig(){
            try{JSONObject cfg=loadConfig();return envelope(true,new JSONObject().put("endpoint",cfg.optString("endpoint"))
                .put("model",cfg.optString("model")).put("enabled",!cfg.optString("key").isEmpty()).toString());}
            catch(Exception e){return envelope(false,"AI 配置无法解密");}
        }
        @JavascriptInterface public String configureAi(String endpoint,String model,String secret){
            try{validEndpoint(endpoint);if(model.trim().isEmpty()||model.length()>150||secret.trim().isEmpty()||secret.length()>1024||secret.contains("\r")||secret.contains("\n"))
                return envelope(false,"请填写有效模型名称和 API Key");
                cancelAiJob("");writeVault("ai.vault",new JSONObject().put("endpoint",endpoint.trim()).put("model",model.trim()).put("key",secret.trim()).toString());
                return envelope(true,"");}
            catch(Exception e){return envelope(false,"只支持完整的 HTTPS 接口地址，配置未保存");}
        }
        @JavascriptInterface public String disableAi(){cancelAiJob("");
            synchronized(diskLock){try{store("ai.vault").delete();if(store("ai.vault").getBaseFile().exists())return envelope(false,"密钥移除失败");return envelope(true,"");}
                catch(Exception e){return envelope(false,"密钥移除失败");}}
        }
        @JavascriptInterface public void choosePhoto(String token){
            runOnUiThread(new Runnable(){public void run(){
                if(photoToken!=null){js("receiveNativePhoto",token,"","图片选择正在进行");return;}
                photoToken=token;Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("image/*").addCategory(Intent.CATEGORY_OPENABLE);
                try{startActivityForResult(i,PHOTO_REQ);}catch(Exception e){photoToken=null;js("receiveNativePhoto",token,"","无法打开系统图片选择器");}
            }});
        }
        @JavascriptInterface public void exportMarkdown(String title,String text){
            if(text.length()>1000000)return;
            runOnUiThread(new Runnable(){public void run(){exportText=text;Intent i=new Intent(Intent.ACTION_CREATE_DOCUMENT).setType("text/markdown")
                .addCategory(Intent.CATEGORY_OPENABLE).putExtra(Intent.EXTRA_TITLE,title.replaceAll("[\\\\/:*?\"<>|]","_")+".md");
                try{startActivityForResult(i,EXPORT_REQ);}catch(Exception e){exportText=null;js("receiveExportResult","无法打开系统文件选择器");}
            }});
        }
        @JavascriptInterface public void exportPortableBackup(String password){startPortable("export",password);}
        @JavascriptInterface public void importPortableBackup(String password){startPortable("import",password);}
        @JavascriptInterface public void scheduleFocusNotification(long endMillis){runOnUiThread(new Runnable(){public void run(){requestFocus(endMillis);}});}
        @JavascriptInterface public void cancelFocusNotification(){runOnUiThread(new Runnable(){public void run(){pendingFocusEnd=0;FocusAlarmReceiver.cancel(MainActivity.this);}});}
        @JavascriptInterface public void enableXingliNotifications(){runOnUiThread(new Runnable(){public void run(){MainActivity.this.enableXingliNotifications();}});}
        @JavascriptInterface public void scheduleXingliReminder(long at){runOnUiThread(new Runnable(){public void run(){requestXingli(at);}});}
        @JavascriptInterface public void cancelXingliReminder(){runOnUiThread(new Runnable(){public void run(){pendingXingliAt=0;XingliReminderReceiver.cancel(MainActivity.this);}});}
        @JavascriptInterface public void requestAi(String id,String kind,String messagesJson){startAi(id,kind,messagesJson,!"test".equals(kind));}
        @JavascriptInterface public void requestAiNonStreaming(String id,String kind,String messagesJson){startAi(id,kind,messagesJson,false);}
        @JavascriptInterface public void cancelAi(String id){cancelAiJob(id);}
    }
    private final class AiJob {
        final String id; volatile boolean cancelled; volatile HttpsURLConnection connection;
        AiJob(String id){this.id=id;}
    }
    private void cancelAiJob(String id){
        AiJob job;
        synchronized(aiLock){
            job=currentAi;if(job==null||(id!=null&&!id.isEmpty()&&!job.id.equals(id)))return;
            job.cancelled=true;currentAi=null;
        }
        final HttpsURLConnection connection=job.connection;
        if(connection!=null)new Thread(new Runnable(){public void run(){connection.disconnect();}},"archive-ai-cancel").start();
        js("receiveNativeAi",job.id,"","已取消");
    }
    private void finishAi(AiJob job,String reply,String error){
        synchronized(aiLock){if(job.cancelled||currentAi!=job)return;currentAi=null;}
        js("receiveNativeAi",job.id,reply,error);
    }
    private void emitDelta(AiJob job,String delta){
        synchronized(aiLock){if(job.cancelled||currentAi!=job)return;}
        js("receiveNativeAiDelta",job.id,delta);
    }
    private void startAi(String id,String kind,String messagesJson,boolean stream){
        if(id==null||id.length()>100||id.isEmpty())return;
        if(messagesJson==null||messagesJson.length()>80000){js("receiveNativeAi",id,"","AI 请求数据超出限制");return;}
        AiJob job=new AiJob(id);
        synchronized(aiLock){if(currentAi!=null){js("receiveNativeAi",id,"","AI 正在回复，请先停止或等待");return;}currentAi=job;}
        aiWorker.execute(new Runnable(){public void run(){
            HttpsURLConnection conn=null;
            try{
                if(job.cancelled)return;
                JSONObject cfg=loadConfig();String secret=cfg.optString("key");if(secret.isEmpty())throw new IOException("AI 未启用");
                URL endpoint=validEndpoint(cfg.getString("endpoint"));
                if(!kind.equals("chat")&&!kind.equals("letter")&&!kind.equals("test"))throw new IOException("AI 请求类型无效");
                JSONArray messages=new JSONArray(messagesJson);
                if(messages.length()<1||messages.length()>54)throw new IOException("AI 消息数量超出限制");
                for(int n=0;n<messages.length();n++){
                    JSONObject m=messages.getJSONObject(n);
                    String role=m.getString("role"),content=m.getString("content");
                    if(!role.equals("system")&&!role.equals("user")&&!role.equals("assistant"))throw new IOException("AI 消息格式无效");
                    if(content.length()>30000)throw new IOException("AI 消息过长");
                }
                byte[] payload=new JSONObject().put("model",cfg.getString("model")).put("messages",messages).put("stream",stream).toString().getBytes(StandardCharsets.UTF_8);
                conn=(HttpsURLConnection)endpoint.openConnection();conn.setInstanceFollowRedirects(false);conn.setConnectTimeout(20000);conn.setReadTimeout(45000);
                job.connection=conn;if(job.cancelled)return;
                conn.setRequestMethod("POST");conn.setRequestProperty("Content-Type","application/json");
                conn.setRequestProperty("Accept",stream?"text/event-stream, application/json":"application/json");
                conn.setRequestProperty("Authorization","Bearer "+secret);conn.setDoOutput(true);conn.setFixedLengthStreamingMode(payload.length);
                try(OutputStream o=conn.getOutputStream()){o.write(payload);}
                int status=conn.getResponseCode();
                if(status<200||status>=300){
                    if(status==400&&stream)throw new IOException("AI 接口返回 HTTP 400，请检查模型配置或尝试非流式重试");
                    if(status==401||status==403)throw new IOException("AI 鉴权失败，请检查 API Key 和权限");
                    if(status==429)throw new IOException("AI 请求受限，请稍后手动重试或检查额度");
                    if(status>=500)throw new IOException("AI 服务暂时异常（HTTP "+status+"），可稍后手动重试");
                    throw new IOException("AI 接口返回 HTTP "+status+"，请检查配置或余额");
                }
                String reply;
                try(InputStream in=conn.getInputStream()){
                    String type=conn.getContentType();
                    if(type!=null&&type.toLowerCase(java.util.Locale.ROOT).contains("text/event-stream")){
                        reply=AiStreamReader.read(in,new AiStreamReader.Delta(){public void emit(String delta){emitDelta(job,delta);}},new AiStreamReader.Cancelled(){public boolean get(){return job.cancelled;}});
                    }else{
                        String raw=new String(readLimited(in,2*1024*1024),StandardCharsets.UTF_8);
                        // Some compatible gateways return ordinary JSON for stream=true; never send a second paid request automatically.
                        reply=new JSONObject(raw).getJSONArray("choices").getJSONObject(0).getJSONObject("message").getString("content");
                    }
                }
                reply=reply.trim();
                if(reply.isEmpty())throw new IOException("AI 接口返回空白内容");
                if(reply.length()>16000)reply=reply.substring(0,16000);
                finishAi(job,reply,"");
            }catch(Exception e){
                String msg=e instanceof IOException?e.getMessage():null;
                if(msg==null||!msg.startsWith("AI "))msg="连接失败，请检查网络、接口和模型配置；可手动重试";
                finishAi(job,"",msg);
            }finally{job.connection=null;if(conn!=null)conn.disconnect();}
        }});
    }
    private JSONObject loadConfig()throws Exception{String x=readVault("ai.vault");return x.isEmpty()?new JSONObject():new JSONObject(x);}
    private URL validEndpoint(String input)throws Exception{
        if(input==null||input.trim().length()>2048)throw new IOException("服务地址无效");
        URL u=new URL(input.trim());
        if(!u.getProtocol().equals("https")||u.getHost().isEmpty()||u.getUserInfo()!=null||u.getRef()!=null
            ||u.getPath().isEmpty()||u.getPath().equals("/"))throw new IOException("服务地址必须为完整 HTTPS 路径");
        return u;
    }
    @Override protected void onActivityResult(int request,int result,Intent data){
        super.onActivityResult(request,result,data);
        if(request==PORTABLE_EXPORT_REQ||request==PORTABLE_IMPORT_REQ){handlePortableResult(result,data);return;}
        if(request==PHOTO_REQ){
            final String token=photoToken;photoToken=null;
            if(token==null)return;
            if(result!=RESULT_OK||data==null||data.getData()==null){js("receiveNativePhoto",token,"","");return;}
            final Uri uri=data.getData();
            worker.execute(new Runnable(){public void run(){
                Bitmap bitmap=null,scaled=null;
                try{
                    BitmapFactory.Options b=new BitmapFactory.Options();b.inJustDecodeBounds=true;
                    try(InputStream in=getContentResolver().openInputStream(uri)){BitmapFactory.decodeStream(in,null,b);}
                    if(b.outWidth<=0||b.outHeight<=0||b.outWidth>50000||b.outHeight>50000)throw new IOException("无效图片");
                    BitmapFactory.Options o=new BitmapFactory.Options();o.inSampleSize=1;
                    while(Math.max(b.outWidth,b.outHeight)/o.inSampleSize>1600)o.inSampleSize*=2;
                    try(InputStream in=getContentResolver().openInputStream(uri)){bitmap=BitmapFactory.decodeStream(in,null,o);}
                    if(bitmap==null)throw new IOException("无法读取图片");
                    int max=Math.max(bitmap.getWidth(),bitmap.getHeight());
                    float scale=Math.min(1f,1024f/max);
                    scaled=Bitmap.createScaledBitmap(bitmap,Math.max(1,Math.round(bitmap.getWidth()*scale)),Math.max(1,Math.round(bitmap.getHeight()*scale)),true);
                    ByteArrayOutputStream out=new ByteArrayOutputStream();int q=85;
                    do{out.reset();scaled.compress(Bitmap.CompressFormat.JPEG,q,out);q-=10;}while(out.size()>350000&&q>=35);
                    if(out.size()>350000)throw new IOException("照片过大");
                    js("receiveNativePhoto",token,"data:image/jpeg;base64,"+Base64.encodeToString(out.toByteArray(),Base64.NO_WRAP),"");
                }catch(Exception e){js("receiveNativePhoto",token,"","图片读取失败，请重新选择");}
                finally{if(scaled!=null&&scaled!=bitmap)scaled.recycle();if(bitmap!=null)bitmap.recycle();}
            }});
        }else if(request==EXPORT_REQ){
            final String body=exportText;exportText=null;if(body==null||result!=RESULT_OK||data==null||data.getData()==null)return;
            final Uri uri=data.getData();
            worker.execute(new Runnable(){public void run(){try(OutputStream out=getContentResolver().openOutputStream(uri,"wt")){if(out==null)throw new IOException();out.write(body.getBytes(StandardCharsets.UTF_8));js("receiveExportResult","已导出 Markdown 文件");}
                catch(Exception e){js("receiveExportResult","导出失败，请重试");}}});
        }
    }
    @Override protected void onPause(){if(web!=null&&ENTRY.equals(web.getUrl()))web.evaluateJavascript("window.onNativePause&&window.onNativePause()",null);super.onPause();}
    @Override protected void onResume(){super.onResume();if(web!=null && ENTRY.equals(web.getUrl()))web.evaluateJavascript("window.onNativeResume&&window.onNativeResume()",null);}
    @Override public void onBackPressed(){
        if(web==null){super.onBackPressed();return;}
        web.evaluateJavascript("window.nativeBack?window.nativeBack():false",new android.webkit.ValueCallback<String>(){public void onReceiveValue(String r){if("false".equals(r)||"null".equals(r))MainActivity.super.onBackPressed();}});
    }
    @Override protected void onDestroy(){destroying=true;cancelAiJob("");aiWorker.shutdownNow();worker.shutdownNow();if(portablePassword!=null){Arrays.fill(portablePassword,'\0');portablePassword=null;}if(web!=null){web.removeJavascriptInterface("ArchiveNative");web.destroy();}super.onDestroy();}
}
