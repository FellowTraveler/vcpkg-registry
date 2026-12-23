set -euo pipefail
cd app
bt=$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 -type d |sort -V|tail -1)
export PATH="$bt:$PATH"
jarfile="$ANDROID_HOME/platforms/android-35/android.jar"
mkdir -p classes dex lib/x86_64
javac -source 8 -target 8 -classpath "$jarfile" -d classes Check.java
d8 --lib "$jarfile" --min-api 26 --output dex classes/org/zeromq/lab/*.class
cp dex/classes.dex .
cp "$(find ../build -name libprobe.so -type f |head -1)" lib/x86_64/
aapt2 link -I "$jarfile" --manifest AndroidManifest.xml -o unsigned.apk
zip -q unsigned.apk classes.dex lib/x86_64/libprobe.so
zipalign -f 4 unsigned.apk aligned.apk
keytool -genkeypair -alias test -keyalg RSA -keystore test.jks -storepass android -keypass android -dname CN=test -validity 1
apksigner sign --ks test.jks --ks-pass pass:android --out check.apk aligned.apk
adb install check.apk
adb logcat -c
adb shell am start -W -n org.zeromq.lab/.Check
for i in {1..185}; do
    adb logcat -d > app.log
    if grep -qE 'IrohLab.*result=|Fatal signal|FATAL EXCEPTION' app.log; then break; fi
    sleep 1
done
grep -E 'IrohLab|android context|FATAL EXCEPTION|UnsatisfiedLinkError|Fatal signal|panicked|test_iroh.cpp' app.log |tail -20 || true
! grep -qE 'android context was not initialized|panicked at' app.log || exit 1
grep -q 'IrohLab.*result=0' app.log
