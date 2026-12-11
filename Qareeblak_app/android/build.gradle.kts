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

subprojects {
    if (name != "app") {
        afterEvaluate {
            val androidExt = extensions.findByName("android")
            if (androidExt != null) {
                val getCompileSdk = androidExt.javaClass.methods.firstOrNull {
                    it.name == "getCompileSdk" && it.parameterCount == 0
                }
                val currentSdk = (getCompileSdk?.invoke(androidExt) as? Int) ?: 0
                if (currentSdk < 37) {
                    val setCompileSdk = androidExt.javaClass.methods.firstOrNull {
                        it.name == "setCompileSdk" && it.parameterCount == 1 &&
                            (it.parameterTypes[0] == Int::class.javaObjectType ||
                                it.parameterTypes[0] == Int::class.javaPrimitiveType)
                    }
                    if (setCompileSdk != null) {
                        setCompileSdk.invoke(androidExt, 37)
                    } else {
                        androidExt.javaClass.methods.firstOrNull {
                            it.name == "compileSdkVersion" && it.parameterCount == 1 &&
                                it.parameterTypes[0] == Int::class.javaPrimitiveType
                        }?.invoke(androidExt, 37)
                    }
                }
            }
        }
    }
}

// AGP 9.3.1 bundled Android Lint invokes JDK 21 List.removeLast() in JavaDocParser.
// Skip lintVital* tasks automatically when building on JDK 17.
allprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach {
        if (JavaVersion.current() < JavaVersion.VERSION_21) {
            enabled = false
        }
    }
}
