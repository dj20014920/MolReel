plugins {
    id("org.jetbrains.kotlin.jvm")
}

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

kotlin {
    compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) }
}

dependencies {
    compileOnly("org.json:json:20250517")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20250517")
}

// Shared fixtures live at the repository root (contracts/, fixtures/, 03_default_config.json).
tasks.test {
    systemProperty("reeldim.repoRoot", rootProject.projectDir.parentFile.absolutePath)
    systemProperty("reeldim.replayOut", layout.buildDirectory.dir("replay").get().asFile.absolutePath)
    maxHeapSize = "1g"
    testLogging { events("failed"); exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL }
}
