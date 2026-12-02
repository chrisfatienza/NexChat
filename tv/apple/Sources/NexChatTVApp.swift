import SwiftUI
import LiveKit
import Foundation
@main struct NexChatTVApp: App {
 @StateObject private var session=TVSession()
 var body: some Scene { WindowGroup { TVScreen(session:session) } }
}
final class RejectRedirects:NSObject,URLSessionTaskDelegate,@unchecked Sendable{
 func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping(URLRequest?)->Void){completionHandler(nil)}
}
@MainActor final class TVSession:ObservableObject{
 let room=Room()
 @Published var signedIn=false
 @Published var connected=false
 @Published var busy=false
 @Published var audio=false
 @Published var message="Use the same account as your active meeting device."
 @Published var videos:[VideoTrack]=[]
 private var origin=URL(string:"https://www.nexchat.nexsights.co")!
 private var csrf="",handoff=""
 private let device=UUID().uuidString.lowercased(),redirects=RejectRedirects()
 private lazy var http:URLSession={let c=URLSessionConfiguration.ephemeral;c.timeoutIntervalForRequest=20;return URLSession(configuration:c,delegate:redirects,delegateQueue:nil)}()
 private var lease:Task<Void,Never>?
 private func fail(_ text:String)->NSError{NSError(domain:"NexChat",code:1,userInfo:[NSLocalizedDescriptionKey:text])}
 func run(_ action:@escaping @MainActor () async throws->Void){guard !busy else{return};busy=true;Task{defer{busy=false};do{try await action()}catch{message=error.localizedDescription}}}
 private func request(_ path:String,method:String="GET",body:[String:Any]?=nil)async throws->[String:Any]{
  guard path.hasPrefix("/api/"),!path.contains(".."),let url=URL(string:path,relativeTo:origin)?.absoluteURL,url.host==origin.host,url.scheme=="https" else{throw fail("Invalid API destination")}
  var req=URLRequest(url:url);req.httpMethod=method;req.setValue(origin.absoluteString.trimmingCharacters(in:CharacterSet(charactersIn:"/")),forHTTPHeaderField:"Origin");req.setValue(csrf,forHTTPHeaderField:"X-CSRF-Token");req.setValue(device,forHTTPHeaderField:"X-NexChat-Device")
  if let body{req.httpBody=try JSONSerialization.data(withJSONObject:body);req.setValue("application/json",forHTTPHeaderField:"Content-Type")}
  let(data,response)=try await http.data(for:req);guard data.count<=5*1024*1024,let response=response as? HTTPURLResponse else{throw fail("Invalid response")}
  let value=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any] ?? [:]
  guard (200..<300).contains(response.statusCode)else{if response.statusCode==401{signedIn=false};throw fail(value["detail"] as? String ?? "Request failed (\(response.statusCode)). Check the canonical HTTPS address.")};return value
 }
 func signIn(server:String,email:String,password:String)async throws{
  guard let u=URL(string:server.trimmingCharacters(in:.whitespacesAndNewlines)),u.scheme=="https",u.host != nil,u.user==nil,u.password==nil,u.query==nil,u.fragment==nil,(u.path.isEmpty||u.path=="/"),(u.port==nil||u.port==443)else{throw fail("Use the canonical HTTPS server origin")};origin=u
  _ = try await request("/api/login",method:"POST",body:["email":email,"password":password]);let p=try await request("/api/me");csrf=p["csrf"] as? String ?? "";signedIn=true;message="On the active call choose Call devices → Add a companion, then enter its code here."
 }
 func connect(code:String)async throws{
  let c=try await request("/api/device-handoffs/claim",method:"POST",body:["code":code,"device_id":device,"label":"NexChat Apple TV"])
  guard let id=c["id"] as? String,let address=c["url"] as? String,let token=c["token"] as? String,let media=URL(string:address),media.scheme=="wss",media.host=="meet-media.nexsights.co",media.user==nil,media.password==nil,media.query==nil,media.fragment==nil,(media.port==nil||media.port==443)else{throw fail("Unexpected media service")}
  handoff=id;audio=false
  do{try await room.connect(url:address,token:token,connectOptions:ConnectOptions(autoSubscribe:false));try await subscriptions()}catch{await disconnect();throw error}
  connected=true;message="TV connected. Audio starts off. Camera and microphone are disabled."
  lease=Task{[weak self] in while !Task.isCancelled{do{try await Task.sleep(nanoseconds:3_000_000_000);guard let self,!self.handoff.isEmpty else{return};_ = try await self.request("/api/device-handoffs/\(self.handoff)/heartbeat",method:"POST");try await self.subscriptions()}catch{if !Task.isCancelled{await self?.disconnect();self?.message="TV session ended or connection interrupted. Request a new code."};return}}}
 }
 func subscriptions()async throws{var next:[VideoTrack]=[];for p in room.remoteParticipants.values{for item in p.videoTracks{if let pub=item as? RemoteTrackPublication{try await pub.set(subscribed:true);if let track=pub.track as? VideoTrack{next.append(track)}}};for item in p.audioTracks{if let pub=item as? RemoteTrackPublication{try await pub.set(subscribed:audio)}}};videos=next}
 func toggleAudio()async throws{audio.toggle();try await subscriptions()}
 func disconnect()async{let id=handoff;handoff="";lease?.cancel();lease=nil;connected=false;videos=[];audio=false;await room.disconnect();if signedIn && !id.isEmpty{_ = try? await request("/api/device-handoffs/\(id)/cancel",method:"POST")}}
 func signOut()async{await disconnect();_ = try? await request("/api/logout",method:"POST");signedIn=false;csrf="";message="Signed out.";http.invalidateAndCancel();http=URLSession(configuration:.ephemeral,delegate:redirects,delegateQueue:nil)}
}
struct TVScreen:View{
 @ObservedObject var session:TVSession
 @State private var server="https://www.nexchat.nexsights.co"
 @State private var email=""
 @State private var password=""
 @State private var code=""
 var body:some View{VStack(alignment:.leading,spacing:24){HStack{Text("NexChat TV").font(.largeTitle.bold());Spacer();if session.signedIn{Button("Sign out"){session.run{await session.signOut()}}}};Text(session.message).foregroundStyle(.secondary);if session.busy{ProgressView()}
 if !session.signedIn{TextField("HTTPS server",text:$server);TextField("Email",text:$email);SecureField("Password",text:$password);Button("Sign in"){session.run{try await session.signIn(server:server,email:email,password:password);password=""}}}
 else if !session.connected{TextField("Device code",text:$code);Button("Connect Apple TV"){session.run{try await session.connect(code:code);code=""}}}
 else{HStack{Button(session.audio ? "Mute TV audio":"Enable TV audio"){session.run{try await session.toggleAudio()}};Button("Disconnect TV"){session.run{await session.disconnect()}}};if session.videos.isEmpty{Spacer();Text("Waiting for video or a shared screen.");Spacer()};ScrollView{LazyVGrid(columns:[GridItem(.adaptive(minimum:600))],spacing:20){ForEach(Array(session.videos.enumerated()),id:\.offset){_,track in SwiftUIVideoView(track,layoutMode:.fit).aspectRatio(16/9,contentMode:.fit)}}}};Spacer(minLength:0)}.padding(64).focusSection().disabled(session.busy)}
}
