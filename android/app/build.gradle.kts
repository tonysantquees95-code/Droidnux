plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "br.vetorial.droidnux"
    compileSdk = 34

    defaultConfig {
        applicationId = "br.vetorial.droidnux"
        minSdk = 26
        targetSdk = 34
        // O CI passa -PversionCode=<número da execução> (sempre sobe); sem isso fica 1 (build local).
        versionCode = (project.findProperty("versionCode") as String?)?.toIntOrNull() ?: 1
        versionName = (project.findProperty("versionName") as String?) ?: "1.0.0"
    }
    buildTypes {
        release { isMinifyEnabled = false }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}
