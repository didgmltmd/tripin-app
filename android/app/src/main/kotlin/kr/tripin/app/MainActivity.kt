package kr.tripin.app

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

/**
 * 공유 받기(인스타 릴스 → 공유 → 트리핀): ACTION_SEND 글을 tripin://save?url=<글> 보기 인텐트로 바꿔
 * app_links(딥링크 한 길)가 받게 한다. 글은 2,000자까지.
 */
class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        intent = asSaveLink(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        val converted = asSaveLink(intent)
        setIntent(converted)
        super.onNewIntent(converted)
    }

    private fun asSaveLink(source: Intent?): Intent? {
        if (source?.action != Intent.ACTION_SEND || source.type?.startsWith("text/") != true) return source
        val text = source.getStringExtra(Intent.EXTRA_TEXT)?.trim()?.take(2000)
        if (text.isNullOrEmpty()) return source
        val link = Uri.Builder().scheme("tripin").authority("save").appendQueryParameter("url", text).build()
        return Intent(Intent.ACTION_VIEW, link).setPackage(packageName)
    }
}
