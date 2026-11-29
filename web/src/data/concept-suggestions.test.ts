import {describe,it,expect} from 'vitest';
import {decodeConceptSuggestions} from './concept-suggestions';
import {appendConceptSuggestions} from '../workspace/ConceptualizationEditor';
describe('object suggestions',()=>{
 it('pairs rationale and inserts text only',()=>{const rows=decodeConceptSuggestions({suggestions:[{text:'a',rationale:'why a'},{text:'b',rationale:'why b'}]});expect(rows.map(r=>r.rationale)).toEqual(['why a','why b']);expect(appendConceptSuggestions(['existing'],rows.map(r=>r.text))).toEqual(['existing','a','b']);});
 it('rejects old strings and malformed objects',()=>{for(const suggestions of [['old'],[{text:'a'}],[{text:'a',rationale:null}]])expect(()=>decodeConceptSuggestions({suggestions})).toThrow();});
 it('keeps empty state and first paired duplicate',()=>{expect(decodeConceptSuggestions({suggestions:[]})).toEqual([]);expect(decodeConceptSuggestions({suggestions:[{text:'a',rationale:'first'},{text:'a',rationale:'second'}]})).toEqual([{text:'a',rationale:'first'}]);});
});
