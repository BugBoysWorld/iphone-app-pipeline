// Reference for android/app/build.gradle.kts in every app (Claude merges this in; it isn't a whole file).
// Version numbers come from android.sh ship (-PversionCode, -PversionName); signing comes from
// environment variables that android.sh loads from ~/.androidkeys/env. Nothing secret goes in the repo.

val pipelineVersionCode = (project.findProperty("versionCode") as String?)?.toInt() ?: 1
val pipelineVersionName = (project.findProperty("versionName") as String?) ?: "1.0"

android {
    defaultConfig {
        applicationId = "{{PREFIX}}.APPNAME"   // same as the iPhone bundle ID; hyphens become underscores
        versionCode = pipelineVersionCode
        versionName = pipelineVersionName
    }

    signingConfigs {
        create("release") {
            val keystore = System.getenv("ANDROID_KEYSTORE")
            if (keystore != null) {
                storeFile = file(keystore)
                storePassword = System.getenv("ANDROID_STORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = false
        }
    }
}
