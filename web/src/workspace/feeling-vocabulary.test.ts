import {expect,it} from 'vitest';
import {readFileSync} from 'node:fs';
import vocabulary from './feeling-vocabulary.json';
it('keeps the same positive feelings after the existing groups on all platforms',()=>{
 const positive=vocabulary.at(-1)!;
 expect(positive.title).toBe('רגשות חיוביים');expect(vocabulary[8].title).toBe('כעס');
 const names=vocabulary.flatMap(g=>g.feelings);expect(new Set(names).size).toBe(names.length);
 for(const path of ['../ios/DiaryFeeling.swift','../android/app/src/main/java/com/cbtipul/app/data/DiaryFeeling.kt']){
  const source=readFileSync(path,'utf8');const line=source.split('\n').find(l=>l.includes('רגשות חיוביים'))!;
  expect([...line.matchAll(/"([^"]+)"/g)].map(m=>m[1])).toEqual([positive.title,...positive.feelings]);
 }
});
