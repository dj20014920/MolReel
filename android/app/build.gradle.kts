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
        versionCode = 15
        versionName = "1.3.0"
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
    // Play Billing 9.1.0 (8 is the Play minimum for new uploads), Block Store for the reinstall-proof trial start,
    // and Play services location for the home geofence.
    implementation("com.android.billingclient:billing:9.1.0")
    implementation("com.google.android.gms:play-services-auth-blockstore:16.4.0")
    implementation("com.google.android.gms:play-services-location:21.4.0")
    // Play services pull in Fragment 1.0, too old for the permission-request contract the home setup uses.
    implementation("androidx.fragment:fragment:1.8.9")
    testImplementation("junit:junit:4.13.2")
    // The unit-test android.jar only has stubs of org.json; ProState saves itself as JSON.
    testImplementation("org.json:json:20250517")
}
