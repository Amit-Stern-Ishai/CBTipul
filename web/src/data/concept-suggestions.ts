export type ConceptSuggestion = {text:string;rationale:string};
export function decodeConceptSuggestions(data:unknown):ConceptSuggestion[]{
 const rows=(data as {suggestions?:unknown})?.suggestions;
 if(!Array.isArray(rows)||rows.length>4||!rows.every(v=>v&&typeof v==='object'&&typeof v.text==='string'&&v.text.trim()&&Array.from(v.text).length<=1500&&typeof v.rationale==='string'))throw new Error('invalid_response');
 const seen=new Set<string>();return rows.filter(v=>!seen.has(v.text)&&!!seen.add(v.text)).map(v=>({text:v.text,rationale:v.rationale}));
}
