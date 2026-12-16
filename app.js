const form=document.querySelector("#composer");
const input=document.querySelector("#message");
const conversation=document.querySelector("#conversation");
const empty=document.querySelector("#empty");
const mic=document.querySelector("#micButton");
const speakToggle=document.querySelector("#speakToggle");
const clearChat=document.querySelector("#clearChat");
const notice=document.querySelector("#notice");
const STORAGE_KEY="ia-personal-conversation-v1";
let readAloud=true;
let recognition=null;
function showEmpty(){if(!conversation.children.length){const node=document.createElement("div");node.id="empty";node.className="empty";node.textContent="Cuando empieces, la conversación aparece acá.";conversation.appendChild(node)}}
function saveConversation(){const items=[...conversation.querySelectorAll(".bubble")].map(node=>({text:node.textContent,who:node.classList.contains("user")?"user":"assistant"}));try{localStorage.setItem(STORAGE_KEY,JSON.stringify(items))}catch(_){notice.textContent="No se pudo guardar en este dispositivo."}}
function addBubble(text,who,save=true){empty?.remove();const item=document.createElement("div");item.className="bubble "+who;item.textContent=text;conversation.appendChild(item);conversation.scrollTop=conversation.scrollHeight;if(save)saveConversation();return item}
function answer(){addBubble("Recibí tu mensaje. La interfaz ya funciona, pero todavía no estoy conectada a un motor de IA. El próximo paso es conectar el servicio de inteligencia artificial de forma segura.","assistant");if(readAloud&&"speechSynthesis"in window){speechSynthesis.cancel();speechSynthesis.speak(new SpeechSynthesisUtterance("Recibí tu mensaje. La interfaz funciona. Todavía falta conectar el motor de inteligencia artificial."))}}
function restoreConversation(){try{const items=JSON.parse(localStorage.getItem(STORAGE_KEY)||"[]");items.forEach(item=>addBubble(item.text,item.who,false));if(!items.length)showEmpty()}catch(_){showEmpty()}}
form.addEventListener("submit",event=>{event.preventDefault();const text=input.value.trim();if(!text)return;addBubble(text,"user");input.value="";input.style.height="auto";answer()});
input.addEventListener("input",()=>{input.style.height="auto";input.style.height=Math.min(input.scrollHeight,120)+"px"});
speakToggle.addEventListener("click",()=>{readAloud=!readAloud;speakToggle.textContent="🔊 Leer respuestas: "+(readAloud?"sí":"no");speakToggle.setAttribute("aria-pressed",String(!readAloud));if(!readAloud&&"speechSynthesis"in window)speechSynthesis.cancel()});
clearChat.addEventListener("click",()=>{conversation.replaceChildren();localStorage.removeItem(STORAGE_KEY);showEmpty();if("speechSynthesis"in window)speechSynthesis.cancel()});
const SpeechRecognition=window.SpeechRecognition||window.webkitSpeechRecognition;
if(SpeechRecognition){recognition=new SpeechRecognition();recognition.lang="es-AR";recognition.interimResults=false;recognition.onresult=event=>{input.value=event.results[0][0].transcript;input.focus()};recognition.onerror=()=>{notice.textContent="No se pudo usar el micrófono. Revisá el permiso de Chrome."};recognition.onend=()=>mic.classList.remove("listening");mic.addEventListener("click",()=>{try{recognition.start();mic.classList.add("listening");notice.textContent="Te estoy escuchando..."}catch(_){notice.textContent="El micrófono ya está activo."}})}else{mic.disabled=true;mic.title="El navegador no ofrece dictado por voz";notice.textContent="Este navegador no ofrece dictado por voz. Podés escribir normalmente."}
restoreConversation();
if("serviceWorker"in navigator&&location.protocol!=="file:"){window.addEventListener("load",()=>navigator.serviceWorker.register("./sw.js").catch(()=>{}))}
