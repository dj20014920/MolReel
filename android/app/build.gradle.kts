plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

val releaseKeystorePath = providers.environmentVariable("MOLREEL_KEYSTORE_PATH").orNull
val releaseKeystorePassword = providers.environmentVariable("MOLREEL_KEYSTORE_PASSWORD").orNull
val releaseKeyAlias = providers.environmentVariable("MOLREEL_KEY_ALIAS").orNull
val releaseKeyPassword = providers.environmentVariable("MOLREEL_KEY_PASSWORD").orNull
val releaseSigningValues = listOf(releaseKeystorePath, releaseKeystorePassword, releaseKeyAlias, releaseKeyPassword)
require(releaseSigningValues.all { it.isNullOrBlank() } || releaseSigningValues.all { !it.isNullOrBlank() }) {
    "Set all four MOLREEL release signing environment variables or leave all four unset."
}

android {
    namespace = "app.reeldim"
    compileSdk = 36

    defaultConfig {
        applicationId = "app.reeldim"
        minSdk = 29
        targetSdk = 36
        versionCode = 10
        versionName = "1.1.0"
    }

    buildFeatures { compose = true }

    val releaseSigning = if (releaseSigningValues.all { !it.isNullOrBlank() }) {
        signingConfigs.create("release") {
            storeFile = file(requireNotNull(releaseKeystorePath))
            storePassword = requireNotNull(releaseKeystorePassword)
            keyAlias = requireNotNull(releaseKeyAlias)
            keyPassword = requireNotNull(releaseKeyPassword)
        }
    } else {
        null
    }

    buildTypes {
        getByName("release") {
            signingConfig = releaseSigning
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2025.09.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.10.1")
    testImplementation("junit:junit:4.13.2")
}
