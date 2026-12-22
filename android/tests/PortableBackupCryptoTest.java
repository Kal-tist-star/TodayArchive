package com.todayarchive.app;

import java.lang.reflect.Method;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.PBEKeySpec;

/** Host JDK test. Compile with PortableBackupCrypto.java; no Android dependencies. */
public final class PortableBackupCryptoTest {
    private static void require(boolean value,String why){if(!value)throw new AssertionError(why);}
    private static void mustReject(byte[] value,char[] pass,String why){
        try{PortableBackupCrypto.decrypt(value,pass);throw new AssertionError("Accepted "+why);}
        catch(AssertionError e){throw e;}catch(Exception expected){}
    }
    public static void main(String[] args)throws Exception{
        // Independent provider verification, including non-ASCII password encoding.
        char[] pass="测试-Archive-1234".toCharArray();
        byte[] salt=new byte[16];for(int i=0;i<16;i++)salt[i]=(byte)i;
        Method m=PortableBackupCrypto.class.getDeclaredMethod("derive",char[].class,byte[].class);m.setAccessible(true);
        byte[] ours=(byte[])m.invoke(null,pass,salt);
        byte[] expected=SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(new PBEKeySpec(pass,salt,210000,256)).getEncoded();
        require(Arrays.equals(ours,expected),"PBKDF2 differs from standard provider");
        byte[] content="{\"schema\":1,\"name\":\"虚构测试\"}".getBytes(StandardCharsets.UTF_8);
        byte[] a=PortableBackupCrypto.encrypt(content,pass),b=PortableBackupCrypto.encrypt(content,pass);
        require(!Arrays.equals(a,b),"fresh random salt and IV each time");
        require(Arrays.equals(content,PortableBackupCrypto.decrypt(a,pass)),"round trip");
        mustReject(a,"wrong-password".toCharArray(),"wrong password");
        b=a.clone();b[b.length-1]^=1;mustReject(b,pass,"tampered ciphertext and tag");
        b=a.clone();b[8]^=1;mustReject(b,pass,"tampered salt/header");
        mustReject(Arrays.copyOf(a,12),pass,"truncated envelope");
        mustReject(new byte[PortableBackupCrypto.MAX_PLAIN+200],pass,"oversize envelope");
        mustReject(a,"short".toCharArray(),"short password");
        System.out.println("PASS portable crypto: standard PBKDF2/HMAC-SHA256, UTF-8, random salt/IV, round trip, wrong-password/tamper/truncation/oversize rejection");
    }
}
