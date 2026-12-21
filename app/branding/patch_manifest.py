"""Toglie l'avvio dalla MainActivity e aggiunge un activity-alias per ogni icona (una sola attiva)."""
import re
import sys

path = sys.argv[1]
s = open(path, encoding="utf-8").read()
if "IconClassico" in s:
    sys.exit(0)
s = re.sub(r"\s*<intent-filter>\s*<action android:name=\"android.intent.action.MAIN\"\s*/>\s*"
           r"<category android:name=\"android.intent.category.LAUNCHER\"\s*/>\s*</intent-filter>", "", s, count=1)
aliases = ""
for alias, suffix, enabled in [("IconClassico", "", "true"), ("IconDoomsday", "_doomsday", "false"),
                               ("IconBrandNewDay", "_brandnewday", "false")]:
    aliases += f"""
        <activity-alias
            android:name=".{alias}"
            android:targetActivity=".MainActivity"
            android:enabled="{enabled}"
            android:exported="true"
            android:icon="@mipmap/ic_launcher{suffix}"
            android:roundIcon="@mipmap/ic_launcher{suffix}_round">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity-alias>"""
s = s.replace("</activity>", "</activity>" + aliases, 1)
open(path, "w", encoding="utf-8").write(s)
print("Icone: alias aggiunti")
