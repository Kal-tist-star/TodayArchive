package com.todayarchive.app;

import org.json.JSONArray;
import org.json.JSONObject;
import java.io.IOException;
import java.nio.charset.StandardCharsets;

/** Reject missing/corrupt required fields before replacing the existing local archive. */
final class PortableArchiveState {
    private PortableArchiveState(){}
    static String sanitize(String raw)throws Exception{
        if(raw==null||raw.getBytes(StandardCharsets.UTF_8).length>PortableBackupCrypto.MAX_PLAIN)throw invalid();
        JSONObject s=new JSONObject(raw);
        if(!(s.opt("schema") instanceof Number)||s.optDouble("schema")!=1)throw invalid();
        text(s,"name",50);text(s,"keeper",50);
        records(s,"records",500,false);records(s,"trash",500,true);
        JSONArray tasks=array(s,"tasks",100);
        for(int i=0;i<tasks.length();i++){JSONObject t=tasks.getJSONObject(i);id(t,"id");text(t,"name",36);bool(t,"done");bool(t,"repeat");text(t,"icon",40);}
        JSONArray chat=array(s,"chat",600);
        for(int i=0;i<chat.length();i++){
            JSONObject m=chat.getJSONObject(i);String role=text(m,"role",16);if(!role.equals("user")&&!role.equals("assistant"))throw invalid();text(m,"text",16000);
        }
        JSONArray memories=array(s,"memories",100);
        for(int i=0;i<memories.length();i++)if(!(memories.get(i) instanceof String)||memories.getString(i).length()>1000)throw invalid();
        JSONArray letters=array(s,"letters",500);
        for(int i=0;i<letters.length();i++){JSONObject l=letters.getJSONObject(i);text(l,"date",10);text(l,"text",20000);bool(l,"opened");}
        array(s,"badgesEarned",100);
        if(s.has("draft")&&!s.isNull("draft"))record(s.getJSONObject("draft"),false,false);
        // 3.1 chat-derived drafts are independent from normal drafts and keep only
        // local user-message IDs. Older backups need not contain these fields.
        if(s.has("chatDraft")&&!s.isNull("chatDraft")){
            JSONObject d=s.getJSONObject("chatDraft");record(d,false,false);
            stringIds(d,"sourceIds",6);if(d.has("partial"))bool(d,"partial");
        }
        if(s.has("archivedChatIds")&&!s.isNull("archivedChatIds"))stringIds(s,"archivedChatIds",600);

        if(s.has("editDrafts")&&!s.isNull("editDrafts")){
            JSONObject drafts=s.getJSONObject("editDrafts");if(drafts.length()>500)throw invalid();
            java.util.Iterator<String> keys=drafts.keys();while(keys.hasNext()){String k=keys.next(); if(!k.matches("[0-9]{1,16}"))throw invalid();JSONObject d=drafts.getJSONObject(k);record(d,false,false);}
        }
        for(String field:new String[]{"xp","taskXp","createdCount","pokeTotal","bond","outfit","timer","endAt","focusTaskId","selected","photo","badge","sessionPokes","taskEdit","memoryEdit"})if(s.has(field)&&!(s.opt(field) instanceof Number))throw invalid();
        for(String field:new String[]{"period","season","taskDay","dayEntered","month","filter","filterDate","filterMood","font","paper"})if(s.has(field)&&!(s.opt(field) instanceof String))throw invalid();
        if(s.has("continuity")&&!s.isNull("continuity")){
            JSONObject c=s.getJSONObject("continuity");
            id(c,"version");String mode=text(c,"mode",20);if(!mode.equals("adaptive")&&!mode.equals("compact"))throw invalid();
            JSONArray a=array(c,"episodes",120);for(int i=0;i<a.length();i++){JSONObject e=a.getJSONObject(i);text(e,"id",60);text(e,"sourceId",60);text(e,"sourceHash",8);text(e,"replyId",60);text(e,"day",10);text(e,"user",320);text(e,"reply",380);}
        }
        // Portable exports must not transfer API settings/credentials or active alarms.
        for(String field:new String[]{"ai","apiKey","api_key","key","secret","endpoint","model","aiConfig","aiConsent"})s.remove(field);
        if(s.has("xingli")&&!s.isNull("xingli")){JSONObject x=s.getJSONObject("xingli");validateXingli(x);x.put("notify",false);x.put("reminderAt",0);x.put("reminderId","");}
        s.put("aiConsent","");s.put("running",false);s.put("endAt",0);s.put("focusTaskId",0);s.put("backup",false);s.put("focusNotify",false);
        return s.toString();
    }
    private static void validateXingli(JSONObject x)throws Exception{
        for(String f:new String[]{"auto","greet","notify"})if(x.has(f))bool(x,f);
        for(String f:new String[]{"version","turns","moodAt","lastTopicAt","reminderAt"})if(x.has(f))id(x,f);
        for(String f:new String[]{"mood","lastVisit","lastTopic","reminderId"})if(x.has(f))text(x,f,120);
        for(String f:new String[]{"meta","candidates"})if(x.has(f)){
            JSONArray a=array(x,f,f.equals("meta")?100:60);
            for(int i=0;i<a.length();i++){JSONObject m=a.getJSONObject(i);
                text(m,"id",50);text(m,"text",1000);text(m,"kind",20);text(m,"source",60);text(m,"sourceId",50);
                id(m,"created");id(m,"updated");if(m.has("replaceId"))text(m,"replaceId",50);
            }
        }
        for(String f:new String[]{"blocked","blockedSources","hidden","hiddenSources","days"})if(x.has(f)){
            JSONArray a=array(x,f,f.equals("days")?60:1000);
            for(int i=0;i<a.length();i++)if(!(a.get(i) instanceof String)||a.getString(i).length()>50)throw invalid();
        }
    }
    private static void records(JSONObject s,String key,int max,boolean deleted)throws Exception{
        JSONArray a=array(s,key,max);for(int i=0;i<a.length();i++)record(a.getJSONObject(i),true,deleted);
    }
    private static void record(JSONObject r,boolean id,boolean deleted)throws Exception{
        if(id)id(r,"id");
        text(r,"title",48);text(r,"body",20000);text(r,"mood",20);text(r,"weather",20);text(r,"tags",200);text(r,"date",10);text(r,"time",10);
        if(!r.getString("date").matches("[0-9]{4}-[0-9]{2}-[0-9]{2}"))throw invalid();
        if(r.has("favorite"))bool(r,"favorite");if(deleted)id(r,"deletedAt");
        JSONArray photos=array(r,"photos",4);
        for(int i=0;i<photos.length();i++){
            if(!(photos.get(i) instanceof String))throw invalid();
            String data=photos.getString(i);if(data.length()>500000||!(data.startsWith("data:image/jpeg;base64,")||data.startsWith("data:image/png;base64,")))throw invalid();
            int offset=data.indexOf(',')+1;if(offset>=data.length())throw invalid();
            for(int n=offset;n<data.length();n++){char c=data.charAt(n);if(!((c>='A'&&c<='Z')||(c>='a'&&c<='z')||(c>='0'&&c<='9')||c=='+'||c=='/'||c=='='))throw invalid();}
        }
    }
    private static void stringIds(JSONObject s,String field,int max)throws Exception{
        JSONArray a=array(s,field,max);
        for(int i=0;i<a.length();i++)if(!(a.get(i) instanceof String)||!a.getString(i).matches("[a-zA-Z0-9_-]{1,60}"))throw invalid();
    }
    private static JSONArray array(JSONObject s,String field,int max)throws Exception{JSONArray a=s.getJSONArray(field);if(a.length()>max)throw invalid();return a;}
    private static String text(JSONObject s,String field,int max)throws Exception{Object o=s.opt(field);if(!(o instanceof String)||((String)o).length()>max)throw invalid();return (String)o;}
    private static void bool(JSONObject s,String field)throws IOException{if(!(s.opt(field) instanceof Boolean))throw invalid();}
    private static void id(JSONObject s,String field)throws IOException{Object o=s.opt(field);if(!(o instanceof Number)||((Number)o).doubleValue()<0||((Number)o).doubleValue()>9007199254740991L)throw invalid();}
    private static IOException invalid(){return new IOException("invalid archive schema");}
}
