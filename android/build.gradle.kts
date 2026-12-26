// Plugin versions are managed centrally in settings.gradle.kts
extra["compileSdkVersion"] = 36

allprojects {
    repositories {
        google()
        mavenCentral()
    }

    // Silences obsolete Java 8 / deprecated API compiler warnings from plugins
    tasks.withType<JavaCompile>().configureEach {
        options.compilerArgs.add("-Xlint:-options")
        options.compilerArgs.add("-Xlint:-deprecation")
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

// Force older Flutter Android library plugins (e.g., :file_picker) to compile against SDK 36
// MUST stay above project.evaluationDependsOn(":app")
subprojects {
    afterEvaluate {
        if (project.plugins.hasPlugin("com.android.library")) {
            val androidExt = extensions.findByName("android")
            if (androidExt != null) {
                val getCompileSdk = androidExt.javaClass.methods.firstOrNull {
                    it.name == "getCompileSdk" && it.parameterTypes.isEmpty()
                }
                val currentSdk = getCompileSdk?.invoke(androidExt) as? Int
                if (currentSdk == null || currentSdk < 36) {
                    val setCompileSdk = androidExt.javaClass.methods.firstOrNull {
                        it.name == "setCompileSdk" && it.parameterTypes.size == 1 &&
                            (it.parameterTypes[0] == Int::class.javaObjectType ||
                                it.parameterTypes[0] == Int::class.javaPrimitiveType)
                    }
                    if (setCompileSdk != null) {
                        setCompileSdk.invoke(androidExt, 36)
                    } else {
                        val setCompileSdkVersion = androidExt.javaClass.methods.firstOrNull {
                            it.name == "compileSdkVersion" && it.parameterTypes.size == 1 &&
                                it.parameterTypes[0] == Int::class.javaPrimitiveType
                        }
                        setCompileSdkVersion?.invoke(androidExt, 36)
                    }
                }
            }
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}