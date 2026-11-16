allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

// Force every Android plugin subproject to compile against SDK 36. Some
// pinned Flutter plugins (e.g. file_picker) still declare compileSdk 34,
// which fails the AAR-metadata check of newer flutter_plugin_android_lifecycle.
// NOTE: must be registered BEFORE the evaluationDependsOn block below,
// otherwise afterEvaluate throws "project is already evaluated".
subprojects {
    afterEvaluate {
        extensions.findByName("android")?.let { androidExt ->
            try {
                val setCompileSdk = androidExt.javaClass.methods.firstOrNull {
                    (it.name == "setCompileSdk" || it.name == "compileSdkVersion") &&
                        it.parameterCount == 1 &&
                        it.parameterTypes[0] == Int::class.javaPrimitiveType
                }
                setCompileSdk?.invoke(androidExt, 36)
            } catch (_: Exception) {
                // Plugins with non-standard android blocks are left untouched.
            }
        }
    }
}

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
