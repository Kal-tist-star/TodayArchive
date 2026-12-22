package com.todayarchive.app;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.util.Arrays;
import javax.crypto.Cipher;
import javax.crypto.Mac;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;

/** Versioned password-protected export. No device key or API secret is stored in this format. */
final class PortableBackupCrypto {
    private static final byte[] MAGIC={'T','A','B','A','K','0','1',0};
    private static final int SALT=16, IV=12, HEADER=MAGIC.length+SALT+IV, ITERATIONS=210000;
    static final int MAX_PLAIN=32*1024*1024;
    private static final SecureRandom RANDOM=new SecureRandom();
    private PortableBackupCrypto(){}
    static byte[] encrypt(byte[] plaintext,char[] password)throws Exception{
        validatePassword(password);
        if(plaintext.length==0||plaintext.length>MAX_PLAIN)throw new IOException("backup size");
        byte[] header=new byte[HEADER];
        System.arraycopy(MAGIC,0,header,0,MAGIC.length);
        byte[] salt=new byte[SALT],iv=new byte[IV];RANDOM.nextBytes(salt);RANDOM.nextBytes(iv);
        System.arraycopy(salt,0,header,MAGIC.length,SALT);System.arraycopy(iv,0,header,MAGIC.length+SALT,IV);
        byte[] key=derive(password,salt);
        try{
            Cipher c=Cipher.getInstance("AES/GCM/NoPadding");c.init(Cipher.ENCRYPT_MODE,new SecretKeySpec(key,"AES"),new GCMParameterSpec(128,iv));c.updateAAD(header);
            byte[] result=new byte[HEADER+c.getOutputSize(plaintext.length)];System.arraycopy(header,0,result,0,HEADER);
            c.doFinal(plaintext,0,plaintext.length,result,HEADER);return result;
        }finally{Arrays.fill(key,(byte)0);}
    }
    static byte[] decrypt(byte[] ciphertext,char[] password)throws Exception{
        validatePassword(password);
        if(ciphertext.length<HEADER+17||ciphertext.length>HEADER+MAX_PLAIN+16)throw new IOException("backup size");
        byte[] header=Arrays.copyOfRange(ciphertext,0,HEADER);
        if(!Arrays.equals(MAGIC,Arrays.copyOfRange(header,0,MAGIC.length)))throw new IOException("backup version");
        byte[] salt=Arrays.copyOfRange(header,MAGIC.length,MAGIC.length+SALT),iv=Arrays.copyOfRange(header,MAGIC.length+SALT,HEADER);
        byte[] key=derive(password,salt);
        try{
            Cipher c=Cipher.getInstance("AES/GCM/NoPadding");c.init(Cipher.DECRYPT_MODE,new SecretKeySpec(key,"AES"),new GCMParameterSpec(128,iv));c.updateAAD(header);
            return c.doFinal(ciphertext,HEADER,ciphertext.length-HEADER);
        }finally{Arrays.fill(key,(byte)0);}
    }
    private static void validatePassword(char[] p)throws IOException{
        if(p==null||p.length<8||p.length>128)throw new IOException("password length");
    }
    // PBKDF2-HMAC-SHA256, single 32-byte output block, using API-24-compatible Mac.
    // Explicit UTF-8 avoids differences among Android/JDK SecretKeyFactory password encoders.
    private static byte[] derive(char[] password,byte[] salt)throws Exception{
        byte[] pwd=new String(password).getBytes(StandardCharsets.UTF_8);
        byte[] u=new byte[32], out=new byte[32];
        try{
            Mac mac=Mac.getInstance("HmacSHA256");mac.init(new SecretKeySpec(pwd,"HmacSHA256"));
            mac.update(salt);mac.update(new byte[]{0,0,0,1});mac.doFinal(u,0);
            System.arraycopy(u,0,out,0,u.length);
            for(int n=1;n<ITERATIONS;n++){mac.update(u);mac.doFinal(u,0);for(int k=0;k<32;k++)out[k]^=u[k];}
            return out;
        }finally{Arrays.fill(pwd,(byte)0);Arrays.fill(u,(byte)0);}
    }
}
