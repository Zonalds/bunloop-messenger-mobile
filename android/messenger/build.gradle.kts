plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
    `maven-publish`
}

android {
    namespace = "com.bunloop.messenger"
    compileSdk = 35
    buildToolsVersion = "35.0.0"

    defaultConfig {
        minSdk = 26
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    publishing {
        singleVariant("release") { withSourcesJar() }
    }
}

kotlin {
    jvmToolchain(21)
    compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
}

val documentationJar by tasks.registering(Jar::class) {
    archiveClassifier.set("javadoc")
    from(layout.projectDirectory.file("README.md"))
}

publishing {
    publications.register<MavenPublication>("release") {
        groupId = "com.bunloop"
        artifactId = "messenger"
        version = providers.gradleProperty("bunloopVersion").orElse("0.1.0").get()
        artifact(documentationJar)

        pom {
            name.set("Bunloop Messenger for Android")
            description.set("Display the Bunloop customer support Messenger in an Android app.")
            url.set("https://github.com/Zonalds/bunloop-messenger-mobile")
            licenses {
                license {
                    name.set("Apache License, Version 2.0")
                    url.set("https://www.apache.org/licenses/LICENSE-2.0.txt")
                    distribution.set("repo")
                }
            }
            developers {
                developer {
                    id.set("bunloop")
                    name.set("Bunloop")
                    organization.set("Bunloop")
                    organizationUrl.set("https://bunloop.com/")
                }
            }
            scm {
                url.set("https://github.com/Zonalds/bunloop-messenger-mobile")
                connection.set("scm:git:https://github.com/Zonalds/bunloop-messenger-mobile.git")
                developerConnection.set("scm:git:ssh://git@github.com/Zonalds/bunloop-messenger-mobile.git")
            }
        }
    }
    repositories {
        maven {
            name = "staging"
            url = uri(layout.buildDirectory.dir("staging"))
        }
    }
}

components.matching { it.name == "release" }.all {
    val releaseComponent = this
    publishing.publications.named<MavenPublication>("release") {
        from(releaseComponent)
    }
}
