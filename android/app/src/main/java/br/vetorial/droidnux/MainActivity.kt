package br.vetorial.droidnux

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast

/**
 * DroidNux: instalador guiado do desktop Linux (Ubuntu + XFCE) no Android.
 * Passo a passo: Termux -> Termux:X11 -> comando de instalação -> abrir o desktop.
 */
class MainActivity : Activity() {

    private companion object {
        const val TERMUX = "com.termux"
        const val TERMUX_X11 = "com.termux.x11"
        const val URL_TERMUX = "https://f-droid.org/packages/com.termux/"
        const val URL_X11 = "https://github.com/termux/termux-x11/releases/tag/nightly"
        const val COMANDO_INSTALAR =
            "curl -fsSL https://raw.githubusercontent.com/tonysantquees95-code/Droidnux/main/get.sh | bash"
        const val PERM_RUN = "com.termux.permission.RUN_COMMAND"
        const val BIN = "/data/data/com.termux/files/usr/bin/"

        // Tema escuro (mesma paleta do ícone)
        val BG = Color.parseColor("#0B1220")
        val CARD = Color.parseColor("#141C2E")
        val BORDA = Color.parseColor("#26324D")
        val TEXTO = Color.parseColor("#EAF0FF")
        val TEXTO2 = Color.parseColor("#9AA8C7")
        val VERDE = Color.parseColor("#3DDC84")
        val LARANJA = Color.parseColor("#FF8A3D")
    }

    private lateinit var prefs: SharedPreferences
    private val handler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        prefs = getSharedPreferences("droidnux", Context.MODE_PRIVATE)
        window.statusBarColor = BG
        window.navigationBarColor = BG
        montar()
        tratarAtalho(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        tratarAtalho(intent)
    }

    /** Atalho do ícone ("Abrir o desktop"): abre direto, sem passar pelos botões. */
    private fun tratarAtalho(i: Intent?) {
        val recebido = i ?: return
        if (recebido.action == "br.vetorial.droidnux.ABRIR") {
            recebido.action = null
            abrirDesktop()
        }
    }

    override fun onResume() {
        super.onResume()
        montar()
    }

    // ---------- Estado ----------

    private fun instalado(pacote: String): Boolean = try {
        packageManager.getPackageInfo(pacote, 0)
        true
    } catch (e: Exception) {
        false
    }

    private fun modo(): String = prefs.getString("modo", "mobile") ?: "mobile"

    // ---------- Interface ----------

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    private fun fundo(cor: Int, raio: Int, borda: Int? = null): GradientDrawable =
        GradientDrawable().apply {
            setColor(cor)
            cornerRadius = dp(raio).toFloat()
            if (borda != null) setStroke(dp(2), borda)
        }

    private fun texto(t: String, tamanho: Float, cor: Int, negrito: Boolean = false): TextView =
        TextView(this).apply {
            text = t
            textSize = tamanho
            setTextColor(cor)
            if (negrito) setTypeface(typeface, Typeface.BOLD)
        }

    private fun espaco(altura: Int): View = View(this).apply {
        layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(altura))
    }

    private fun botao(rotulo: String, principal: Boolean, aoTocar: () -> Unit): TextView =
        TextView(this).apply {
            text = rotulo
            textSize = 16f
            gravity = Gravity.CENTER
            setTypeface(typeface, Typeface.BOLD)
            setTextColor(if (principal) Color.parseColor("#06210F") else TEXTO)
            background = if (principal) fundo(VERDE, 14) else fundo(Color.TRANSPARENT, 14, BORDA)
            setPadding(dp(16), dp(14), dp(16), dp(14))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(10) }
            setOnClickListener { aoTocar() }
        }

    private fun cartao(
        numero: Int, titulo: String, descricao: String, pronto: Boolean,
        conteudo: LinearLayout.() -> Unit
    ): LinearLayout = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        background = fundo(CARD, 18, if (pronto) VERDE else BORDA)
        setPadding(dp(18), dp(16), dp(18), dp(18))
        layoutParams = LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT
        ).apply { bottomMargin = dp(14) }

        val linha = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        linha.addView(texto("$numero  $titulo", 18f, TEXTO, true).apply {
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        })
        linha.addView(texto(if (pronto) "✓ Pronto" else "Pendente", 13f, if (pronto) VERDE else LARANJA, true))
        addView(linha)
        addView(texto(descricao, 14f, TEXTO2).apply { setPadding(0, dp(6), 0, 0) })
        conteudo()
    }

    private fun montar() {
        val termux = instalado(TERMUX)
        val x11 = instalado(TERMUX_X11)
        val instalou = prefs.getBoolean("instalou", false)

        val raiz = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(24), dp(20), dp(28))
        }

        raiz.addView(texto("DroidNux", 32f, TEXTO, true))
        raiz.addView(texto("Um desktop Linux completo no seu Android", 15f, TEXTO2).apply {
            setPadding(0, dp(4), 0, dp(22))
        })

        raiz.addView(cartao(
            1, "Termux", "O terminal onde o Linux roda. Instale pelo F-Droid (a versão da Play Store não funciona).", termux
        ) {
            if (!termux) addView(botao("Baixar o Termux", true) { abrirUrl(URL_TERMUX) })
        })

        raiz.addView(cartao(
            2, "Termux:X11", "A tela do desktop. Na página, baixe o termux-x11-default-release.apk e instale (não o sharedUid).", x11
        ) {
            if (!x11) addView(botao("Baixar o Termux:X11", true) { abrirUrl(URL_X11) })
        })

        raiz.addView(cartao(
            3, "Instalar o Linux", "Copia o comando e abre o Termux. Cole lá (toque e segure, depois Colar) e aguarde terminar.", instalou
        ) {
            if (termux && x11) {
                addView(botao("Copiar comando e abrir o Termux", !instalou) {
                    copiar(COMANDO_INSTALAR)
                    Toast.makeText(this@MainActivity, "Comando copiado. Cole no Termux.", Toast.LENGTH_LONG).show()
                    abrirApp(TERMUX)
                })
                addView(botao(if (instalou) "Marcar como não instalado" else "Já terminei a instalação", false) {
                    prefs.edit().putBoolean("instalou", !instalou).apply()
                    montar()
                })
            } else {
                addView(texto("Conclua os passos 1 e 2 primeiro.", 14f, LARANJA).apply {
                    setPadding(0, dp(10), 0, 0)
                })
            }
        })

        raiz.addView(cartao(
            4, "Usar o desktop", "Escolha a tela e abra. O desktop aparece no Termux:X11.", false
        ) {
            addView(espaco(10))
            addView(seletorDeModo())
            addView(botao("Abrir o desktop", true) { abrirDesktop() })
            addView(botao("Atualizar o sistema", false) { executar("minipc-update", emptyArray(), "minipc-update") })
        })

        raiz.addView(cartao(
            5, "Se o desktop fechar sozinho",
            "O Android encerra apps pesados em segundo plano. Para evitar: nas Opções do desenvolvedor, ative \"Desativar restrições de processos filhos\" (se existir) e deixe o Termux sem restrição de bateria.", false
        ) {
            addView(botao("Corrigir as quedas (guiado)", true) {
                copiar("minipc-update; minipc-corrigir")
                Toast.makeText(this@MainActivity, "Comando copiado. Cole no Termux e siga os passos.", Toast.LENGTH_LONG).show()
                abrirApp(TERMUX)
            })
            addView(botao("Opções do desenvolvedor", false) {
                abrirConfig(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS)
            })
            addView(botao("Bateria (deixar o Termux sem restrição)", false) {
                abrirConfig(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            })
        })

        raiz.addView(texto("DroidNux · Vetorial Tech", 12f, TEXTO2).apply {
            gravity = Gravity.CENTER
            setPadding(0, dp(6), 0, 0)
        })

        val rolagem = ScrollView(this).apply {
            setBackgroundColor(BG)
            fitsSystemWindows = true
            isFillViewport = true
            addView(raiz)
        }
        setContentView(rolagem)
    }

    /** Três opções lado a lado; a escolhida fica marcada com ✓ e borda verde. */
    private fun seletorDeModo(): LinearLayout {
        val opcoes = listOf(
            Triple("mobile", "Celular", "--mobile"),
            Triple("grande", "Celular grande", "--mobile-grande"),
            Triple("monitor", "Monitor/TV", "--monitor")
        )
        val atual = modo()
        return LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            for ((id, nome, _) in opcoes) {
                val marcada = id == atual
                addView(TextView(context).apply {
                    text = if (marcada) "✓ $nome" else nome
                    textSize = 14f
                    gravity = Gravity.CENTER
                    setTextColor(if (marcada) VERDE else TEXTO2)
                    if (marcada) setTypeface(typeface, Typeface.BOLD)
                    background = fundo(if (marcada) Color.parseColor("#12301F") else Color.TRANSPARENT, 12,
                        if (marcada) VERDE else BORDA)
                    setPadding(dp(6), dp(14), dp(6), dp(14))
                    layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                        marginStart = dp(4); marginEnd = dp(4)
                    }
                    setOnClickListener {
                        prefs.edit().putString("modo", id).apply()
                        montar()
                    }
                })
            }
        }
    }

    // ---------- Ações ----------

    private fun abrirUrl(url: String) {
        try {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
        } catch (e: Exception) {
            Toast.makeText(this, "Não consegui abrir o navegador.", Toast.LENGTH_LONG).show()
        }
    }

    private fun abrirConfig(acao: String) {
        try {
            startActivity(Intent(acao))
        } catch (e: Exception) {
            Toast.makeText(this, "Não consegui abrir essa tela. Procure nas Configurações do Android.", Toast.LENGTH_LONG).show()
        }
    }

    private fun abrirApp(pacote: String) {
        val intent = packageManager.getLaunchIntentForPackage(pacote)
        if (intent != null) startActivity(intent)
        else Toast.makeText(this, "App não instalado.", Toast.LENGTH_LONG).show()
    }

    private fun copiar(t: String) {
        val cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        cm.setPrimaryClip(ClipData.newPlainText("DroidNux", t))
    }

    private fun abrirDesktop() {
        val argumento = when (modo()) {
            "grande" -> "--mobile-grande"
            "monitor" -> "--monitor"
            else -> "--mobile"
        }
        val enviou = executar("minipc", arrayOf(argumento), "minipc $argumento")
        if (enviou) handler.postDelayed({ abrirApp(TERMUX_X11) }, 2500)
    }

    /**
     * Pede ao Termux para rodar um comando (RUN_COMMAND). Se o Android ou o Termux
     * não permitirem, copia o comando e abre o Termux para colar.
     */
    private fun executar(comando: String, args: Array<String>, textoManual: String): Boolean {
        if (!instalado(TERMUX)) {
            Toast.makeText(this, "Instale o Termux primeiro.", Toast.LENGTH_LONG).show()
            return false
        }
        if (checkSelfPermission(PERM_RUN) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(PERM_RUN), 1)
            Toast.makeText(this, "Permita o acesso ao Termux e toque de novo.", Toast.LENGTH_LONG).show()
            return false
        }
        return try {
            val intent = Intent("com.termux.RUN_COMMAND")
                .setClassName(TERMUX, "com.termux.app.RunCommandService")
                .putExtra("com.termux.RUN_COMMAND_PATH", BIN + comando)
                .putExtra("com.termux.RUN_COMMAND_ARGUMENTS", args)
                .putExtra("com.termux.RUN_COMMAND_WORKDIR", "/data/data/com.termux/files/home")
                .putExtra("com.termux.RUN_COMMAND_BACKGROUND", true)
            startService(intent)
            Toast.makeText(this, "Pedido enviado ao Termux.", Toast.LENGTH_SHORT).show()
            true
        } catch (e: Exception) {
            copiar(textoManual)
            Toast.makeText(
                this,
                "Não deu para abrir direto. Copiei \"$textoManual\": cole no Termux.",
                Toast.LENGTH_LONG
            ).show()
            abrirApp(TERMUX)
            false
        }
    }
}
