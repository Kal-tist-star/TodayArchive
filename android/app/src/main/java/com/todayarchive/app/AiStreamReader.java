package com.todayarchive.app;
import java.io.*;
import java.nio.charset.StandardCharsets;
import org.json.JSONArray;
import org.json.JSONObject;

/** OpenAI-compatible Server-Sent Events. Limit all reads, skip reasoning, no automatic re-request. */
final class AiStreamReader {
    interface Delta {void emit(String token);}
    interface Cancelled {boolean get();}
    private static final int MAX_CHARS=2*1024*1024, MAX_REPLY=16000;
    private AiStreamReader(){}
    static String read(InputStream input,Delta listener,Cancelled cancelled)throws Exception{
        BufferedReader reader=new BufferedReader(new InputStreamReader(input,StandardCharsets.UTF_8));
        StringBuilder message=new StringBuilder(),event=new StringBuilder(),line=new StringBuilder();
        boolean done=false,finished=false;
        int total=0,c;
        while(!cancelled.get()&&(c=reader.read())!=-1){
            if(++total>MAX_CHARS)throw new IOException("AI 返回数据超出限制");
            if(c=='\r')continue;
            if(c!='\n'){line.append((char)c);if(line.length()>256*1024)throw new IOException("AI 流式数据行过长");continue;}
            String field=line.toString();line.setLength(0);
            if(field.startsWith("\ufeff"))field=field.substring(1);
            if(field.isEmpty()){
                if(event.length()==0)continue;
                String data=event.toString().trim();event.setLength(0);
                if(data.equals("[DONE]")){done=true;break;}
                finished|=consume(data,message,listener);
                if(message.length()>=MAX_REPLY)return message.toString();
            }else if(field.startsWith("data:")){
                String datum=field.substring(5);if(datum.startsWith(" "))datum=datum.substring(1);
                if(event.length()>0)event.append('\n');event.append(datum);
            }
        }
        if(cancelled.get())throw new IOException("AI 已取消");
        if(line.length()>0&&line.toString().startsWith("data:")){if(event.length()>0)event.append('\n');event.append(line.substring(5).trim());}
        if(event.length()>0){String data=event.toString().trim();if(data.equals("[DONE]"))done=true;else finished|=consume(data,message,listener);}
        if(!done&&!finished)throw new IOException("AI 流式回复中断，可手动重试");
        return message.toString();
    }
    private static boolean consume(String data,StringBuilder reply,Delta listener)throws Exception{
        JSONObject json=new JSONObject(data);
        if(json.has("error")&&!json.isNull("error"))throw new IOException("AI 服务返回流式错误，可手动重试");
        JSONArray choices=json.optJSONArray("choices");if(choices==null||choices.length()==0)return false;
        JSONObject choice=choices.getJSONObject(0),delta=choice.optJSONObject("delta");
        String text=delta==null||delta.isNull("content")?"":delta.optString("content","");
        if(!text.isEmpty()){
            int remain=MAX_REPLY-reply.length();if(remain>0){if(text.length()>remain)text=text.substring(0,remain);reply.append(text);listener.emit(text);}
        }
        return !choice.isNull("finish_reason");
    }
}
