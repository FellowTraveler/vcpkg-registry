package org.zeromq.lab;
import android.app.Activity;
import android.app.Application;
import android.os.Bundle;
import android.util.Log;
public class Check extends Activity {
    static { System.loadLibrary("probe"); }
    private static native int verify(Application app, Activity activity);
    public void onCreate(Bundle b) {
        super.onCreate(b);
        new Thread(() -> Log.i("IrohLab", "result=" + verify(getApplication(), this))).start();
    }
}
