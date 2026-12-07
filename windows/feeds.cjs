const community = 'https://mcindex.gg/capes/news';
const official = 'https://www.minecraft.net/sitemap.xml';
const videos = 'https://www.youtube.com/feeds/videos.xml?channel_id=UC1sELGmy5jp5fQUugmuYlXQ';
const guide = 'https://www.minecraft.net/en-us/article/minecraft-dungeons-ii-capes-promos';
const guides = [
  { title:'Snow Golem Cape', detail:'Redeem ALWAYSFROSTY in Minecraft Dungeons II with the same Microsoft account you use for Java Edition.', url:guide },
  { title:'Hero Cape', detail:'Play the original Minecraft Dungeons, then sign in to Dungeons II and Java Edition with the same Microsoft account.', url:guide },
].map(item=>({...item,kind:'Claim guide',source:'Minecraft',date:'2026-12-31',guide:true}));
const clean = value => value.replace(/<[^>]*>/g,'').replace(/&quot;/g,'"').replace(/&#(?:39|x27);/g,"'").replace(/&amp;/g,'&').replace(/\s+/g,' ').trim();
function safe(value, base) {
  try { const url = new URL(clean(value),base); return url.protocol==='https:' && !url.username && !url.password ? url.href : null; }
  catch { return null; }
}
function parseCommunity(html) {
  return [...html.matchAll(/<li class="cn-item" data-kind="([^"]+)">([\s\S]*?)<\/li>/gi)].flatMap(([,kind,body])=>{
    if (!/data-edition="(?:java|both)"/i.test(body)) return [];
    const title = clean(body.match(/<h2[^>]*>([\s\S]*?)<\/h2>/i)?.[1] ?? '');
    const date = body.match(/<time datetime="([^"]+)"/i)?.[1];
    if (!title || !date || !Number.isFinite(Date.parse(date))) return [];
    const links = [...body.matchAll(/href="([^"]+)"/gi)].map(match=>safe(match[1],community)).filter(Boolean);
    const original = links.find(url=>new URL(url).host !== new URL(community).host);
    const url = original ?? links[0] ?? community;
    const detail = [...body.matchAll(/<p class="cn-(?:body|how)">([\s\S]*?)<\/p>/gi)].map(match=>clean(match[1])).join('\n\n');
    const host = new URL(url).hostname;
    return [{id:kind+url+title+(kind==='wave'?date:''),kind,title,date,url,detail,source:host.endsWith('.minecraft.net')?'Minecraft via mcindex':host==='x.com'||host==='twitter.com'?'X via mcindex':'mcindex'}];
  });
}
function parseOfficial(xml) {
  return [...xml.matchAll(/<url(?:\s[^>]*)?>([\s\S]*?)<\/url>/gi)].flatMap(([,row])=>{
    const url = safe(row.match(/<loc>([^<]+)<\/loc>/i)?.[1] ?? '');
    if (!url) return [];
    const {hostname,pathname} = new URL(url);
    if (!['minecraft.net','www.minecraft.net'].includes(hostname) || !pathname.startsWith('/en-us/article/')) return [];
    const slug = pathname.split('/').pop();
    if (!/(^|-)capes?(-|$)/i.test(slug)) return [];
    return [{id:url,url,title:slug.replace(/-/g,' ').replace(/^./,c=>c.toUpperCase()),date:row.match(/<lastmod>([^<]+)/i)?.[1] ?? '',source:'Minecraft',kind:'announcement',detail:'Open the official source for eligibility and redemption instructions.'}];
  });
}
function parseVideos(xml) {
  return [...xml.matchAll(/<entry>([\s\S]*?)<\/entry>/gi)].flatMap(([,row])=>{
    const title = clean(row.match(/<title>([\s\S]*?)<\/title>/i)?.[1] ?? '');
    const id = row.match(/<yt:videoId>([\w-]{11})<\/yt:videoId>/)?.[1];
    if (!id || !/\bcapes?\b/i.test(title)) return [];
    const url = 'https://www.youtube.com/watch?v='+id;
    return [{id:url,url,title,date:row.match(/<published>([^<]+)/i)?.[1] ?? '',source:'Minecraft on YouTube',kind:'announcement',detail:'Watch the official Minecraft video for details.'}];
  });
}
module.exports = { guides, feeds:[['Community',community,parseCommunity],['Minecraft',official,parseOfficial],['YouTube',videos,parseVideos]], parseCommunity, parseOfficial };
