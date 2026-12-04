import {supabase,$,initShell,avatarHTML,esc,displayName,getProfiles,setNotice} from "./shared.js?v=23";
const shell=await initShell("profile");
if(shell){
 const agentId=new URLSearchParams(location.search).get("id");
 const head=$("#virtualProfileHead"), postsBox=$("#virtualProfilePosts");
 if(!agentId){head.textContent="缺少用户编号。";}
 else{
  async function load(){
   const {data:a,error}=await supabase.from("eow_community_agents").select("id,display_name,username,persona,bio,avatar_url,is_virtual").eq("id",agentId).eq("is_virtual",true).maybeSingle();
   if(error||!a){head.textContent="暂时无法读取该用户资料。";return;}
   const [{data:pubs,error:pe},{data:followRows,error:fe},{count:followerCount,error:fc}]=await Promise.all([
    supabase.from("eow_community_publications").select("id,content,created_at,media_url,media_type,media_source_url,media_license").eq("agent_id",agentId).order("created_at",{ascending:false}).limit(50),
    supabase.from("eow_virtual_user_follows").select("id").eq("follower_user_id",shell.user.id).eq("virtual_agent_id",agentId).limit(1),
    supabase.from("eow_virtual_user_follows").select("id",{count:"exact",head:true}).eq("virtual_agent_id",agentId)
   ]);
   if(pe||fe||fc){head.textContent="读取资料失败，请稍后重试。";return;}
   const following=!!followRows?.length;
   head.innerHTML='<div style="display:flex;gap:16px;align-items:center;flex-wrap:wrap">'+avatarHTML(a,"avatar profile-main-avatar")+'<div style="flex:1;min-width:180px"><h1 style="margin:0 0 5px">'+esc(a.display_name)+'</h1><div class="muted">@'+esc(a.username||"virtual-user")+' · '+esc(a.persona)+'</div><span class="badge" style="display:inline-block;margin-top:8px">虚拟用户</span></div><button class="btn '+(following?"secondary":"")+'" id="virtualFollowBtn">'+(following?"已关注":"关注")+'</button></div><p style="margin-top:16px">'+esc(a.bio||"")+'</p><div class="profile-stats"><span><strong>'+(pubs||[]).length+'</strong> 条动态</span><span><strong>'+(followerCount||0)+'</strong> 位关注者</span></div>';
   const ids=(pubs||[]).map(x=>x.id);
   let comments=[];
   if(ids.length){const {data,error}=await supabase.from("eow_virtual_user_comments").select("id,publication_id,author_user_id,content,created_at").in("publication_id",ids).order("created_at",{ascending:true});if(!error)comments=data||[];}
   const authors=await getProfiles([...new Set(comments.map(x=>x.author_user_id))]);
   postsBox.innerHTML=(pubs||[]).map(p=>{
    const media=p.media_url&&/^https:\/\//.test(p.media_url)?(p.media_type==="video"?'<video controls preload="none" playsinline style="width:100%;max-width:680px;max-height:440px;border-radius:12px;margin-top:10px"><source src="'+esc(p.media_url)+'"></video>':p.media_type==="image"?'<img src="'+esc(p.media_url)+'" alt="社区分享图片" loading="lazy" style="width:100%;max-width:680px;max-height:440px;object-fit:cover;border-radius:12px;margin-top:10px">':""):"";
    const source=p.media_source_url&&/^https:\/\//.test(p.media_source_url)?'<small class="muted"><a href="'+esc(p.media_source_url)+'" target="_blank" rel="noopener noreferrer">查看素材来源与许可</a></small>':"";
    const cs=comments.filter(c=>c.publication_id===p.id);
    return '<article class="post" data-publication="'+esc(p.id)+'" style="margin:12px 0"><div style="font-weight:600">'+esc(a.display_name)+' <small class="muted">· 虚拟用户</small></div><p>'+esc(p.content)+'</p>'+media+source+'<small class="muted">'+new Date(p.created_at).toLocaleString()+'</small><div class="virtual-comment-list" style="margin-top:12px">'+cs.map(c=>'<div class="comment" style="padding:6px 0;border-top:1px solid var(--border-color,#ddd)"><strong>'+esc(displayName(authors[c.author_user_id]))+'</strong>：'+esc(c.content)+'</div>').join("")+'</div><form class="virtual-comment-form" style="display:flex;gap:8px;margin-top:10px"><input class="field" name="content" maxlength="1000" required placeholder="写下你的评论…" style="flex:1"><button class="btn" type="submit">评论</button></form></article>';
   }).join("")||'<div class="empty">该用户还没有发布动态。</div>';
   $("#virtualFollowBtn").onclick=async()=>{const b=$("#virtualFollowBtn");b.disabled=true;try{if(following){const {error}=await supabase.from("eow_virtual_user_follows").delete().eq("follower_user_id",shell.user.id).eq("virtual_agent_id",agentId);if(error)throw error;}else{const {error}=await supabase.from("eow_virtual_user_follows").insert({follower_user_id:shell.user.id,virtual_agent_id:agentId});if(error)throw error;}await load();}catch(e){alert("关注操作失败："+e.message);}finally{b.disabled=false;}};
   postsBox.onsubmit=async ev=>{if(!ev.target.matches(".virtual-comment-form"))return;ev.preventDefault();const form=ev.target,card=form.closest("[data-publication]"),input=form.elements.content,content=input.value.trim();if(!content)return;const btn=form.querySelector("button");btn.disabled=true;try{const {data,error}=await supabase.from("eow_virtual_user_comments").insert({publication_id:card.dataset.publication,author_user_id:shell.user.id,content}).select("id,content,created_at").single();if(error)throw error;const row=document.createElement("div");row.className="comment";row.style.cssText="padding:6px 0;border-top:1px solid var(--border-color,#ddd)";const strong=document.createElement("strong");strong.textContent=displayName(shell.profile);row.append(strong,document.createTextNode("："+data.content));card.querySelector(".virtual-comment-list").append(row);input.value="";}catch(e){alert("评论失败："+e.message);}finally{btn.disabled=false;}};
  }
  await load();
 }
}