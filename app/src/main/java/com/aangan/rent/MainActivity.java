package com.aangan.rent;
import android.app.Activity;
import android.os.Bundle;
import android.content.Intent;
import org.json.JSONObject;
import android.widget.Toast;
import android.net.Uri;
import android.webkit.*;
import android.view.View;
import android.widget.FrameLayout;
import android.view.WindowInsetsController;
import android.view.WindowInsets;
import androidx.webkit.WebViewAssetLoader;

public class MainActivity extends Activity {
 private WebView web;
 private String pendingAuth;
 private boolean pageReady=false, delivering=false;
 private static final String AUTH_HOST="cqikbyhdbofyiuhdlqzk.supabase.co";
 private static final String AUTH_RETURN="com.aangan.rent://auth/callback";
 private ValueCallback<Uri[]> chooser;
 private static final int PICK=100;
 @Override public void onCreate(Bundle state){
  super.onCreate(state);
  captureAuth(getIntent());
  web=new WebView(this); web.setBackgroundColor(0xfff8f7f3);
  FrameLayout root=new FrameLayout(this);root.setBackgroundColor(0xfff8f7f3);root.addView(web,new FrameLayout.LayoutParams(-1,-1));
  if(android.os.Build.VERSION.SDK_INT>=30){getWindow().setDecorFitsSystemWindows(false);root.setOnApplyWindowInsetsListener((v,insets)->{android.graphics.Insets bars=insets.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout());android.graphics.Insets ime=insets.getInsets(WindowInsets.Type.ime());v.setPadding(bars.left,bars.top,bars.right,Math.max(bars.bottom,ime.bottom));return insets;});}
  setContentView(root);
  if(android.os.Build.VERSION.SDK_INT>=30){WindowInsetsController c=getWindow().getInsetsController();if(c!=null)c.setSystemBarsAppearance(WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS|WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS,WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS|WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS);root.requestApplyInsets();}
  WebSettings s=web.getSettings(); s.setJavaScriptEnabled(true); s.setDomStorageEnabled(true);s.setAllowFileAccess(false);s.setAllowContentAccess(true);s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
  final WebViewAssetLoader loader=new WebViewAssetLoader.Builder().addPathHandler("/assets/",new WebViewAssetLoader.AssetsPathHandler(this)).build();
  web.setWebViewClient(new WebViewClient(){
   @Override public WebResourceResponse shouldInterceptRequest(WebView v,WebResourceRequest r){return loader.shouldInterceptRequest(r.getUrl());}
   @Override public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){
    Uri u=r.getUrl();
    if("https".equals(u.getScheme())&&"appassets.androidplatform.net".equals(u.getHost())&&u.getPort()==-1&&u.getUserInfo()==null&&u.getPath()!=null&&u.getPath().startsWith("/assets/"))return false;
    if(r.isForMainFrame()&&"https".equals(u.getScheme())&&AUTH_HOST.equals(u.getHost())&&u.getUserInfo()==null&&u.getPort()==-1&&"/auth/v1/authorize".equals(u.getPath())&&"google".equals(u.getQueryParameter("provider"))&&AUTH_RETURN.equals(u.getQueryParameter("redirect_to"))&&"s256".equals(u.getQueryParameter("code_challenge_method"))){
     String challenge=u.getQueryParameter("code_challenge");
     if(challenge!=null&&challenge.matches("[A-Za-z0-9_-]{43}")){
      try{startActivity(new Intent(Intent.ACTION_VIEW,u).addCategory(Intent.CATEGORY_BROWSABLE));}catch(Exception ex){Toast.makeText(MainActivity.this,"Install a browser to sign in with Google.",Toast.LENGTH_LONG).show();}
     }
    }
    return true;
   }
   @Override public void onPageFinished(WebView v,String url){super.onPageFinished(v,url);if("https://appassets.androidplatform.net/assets/index.html".equals(url)){pageReady=true;deliverAuth();}}
  });
  web.setWebChromeClient(new WebChromeClient(){@Override public boolean onShowFileChooser(WebView v,ValueCallback<Uri[]> cb,FileChooserParams params){if(chooser!=null)chooser.onReceiveValue(null);chooser=cb;try{Intent intent=new Intent(Intent.ACTION_OPEN_DOCUMENT);intent.setType("image/*");intent.addCategory(Intent.CATEGORY_OPENABLE);startActivityForResult(intent,PICK);return true;}catch(Exception e){chooser.onReceiveValue(null);chooser=null;return false;}}});
  web.loadUrl("https://appassets.androidplatform.net/assets/index.html");
 }
 private void captureAuth(Intent intent){
  if(intent==null||!Intent.ACTION_VIEW.equals(intent.getAction()))return;
  Uri u=intent.getData();
  if(u!=null&&"com.aangan.rent".equals(u.getScheme())&&"auth".equals(u.getHost())&&"/callback".equals(u.getPath())&&u.getPort()==-1&&u.getUserInfo()==null&&u.getFragment()==null&&u.toString().length()<4096){pendingAuth=u.toString();}
  intent.setData(null);
 }
 private void deliverAuth(){
  if(!pageReady||web==null||pendingAuth==null||delivering)return;
  final String value=pendingAuth;delivering=true;
  web.evaluateJavascript("typeof window.aanganGoogleCallback==='function' && window.aanganGoogleCallback("+JSONObject.quote(value)+")",result->{delivering=false;if("true".equals(result)&&value.equals(pendingAuth))pendingAuth=null;});
 }
 @Override protected void onNewIntent(Intent intent){super.onNewIntent(intent);setIntent(intent);captureAuth(intent);deliverAuth();}
 @Override protected void onActivityResult(int request,int result,Intent data){super.onActivityResult(request,result,data);if(request==PICK&&chooser!=null){chooser.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(result,data));chooser=null;}}
 @Override public void onBackPressed(){web.evaluateJavascript("window.aanganBack ? window.aanganBack() : false",value->{if(!"true".equals(value))super.onBackPressed();});}
}
