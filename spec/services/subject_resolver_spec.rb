require 'spec_helper'

RSpec.describe SpreeExperiments::SubjectResolver do
  let(:user) { Spree.user_class.create!(email: 'one@example.com') }
  let(:other_user) { Spree.user_class.create!(email: 'two@example.com') }

  def experiment(key = 'exp')
    Spree::Experiment.create!(
      key: key, name: key, surface: 'app', status: 'running', fallback_variant: 'control',
      variants_attributes: [{ key: 'control', weight: 50, position: 0 },
                            { key: 'treatment', weight: 50, position: 1 }]
    )
  end

  def assign(subject_key)
    SpreeExperiments::Assigner.assign(subject_key: subject_key, attributes: {}, surface: 'app')
  end

  describe '.resolve' do
    it 'uses the anon ID for an anonymous subject' do
      expect(described_class.resolve(anon_id: 'anon-1')).to eq 'anon-1'
    end

    it 'falls back to the anon ID for a user with no alias' do
      expect(described_class.resolve(anon_id: 'anon-1', user: user)).to eq 'anon-1'
    end

    it "uses the user's key once the user has an alias" do
      described_class.identify!(anon_id: 'anon-1', user: user)
      expect(described_class.resolve(anon_id: 'anon-9', user: user)).to eq 'anon-1'
    end

    context "when the anon ID is linked to another user (shared device)" do
      before { described_class.identify!(anon_id: 'device', user: user) }

      it "gives the second user a per-user key instead of the first user's" do
        key = described_class.resolve(anon_id: 'device', user: other_user)
        expect(key).to eq "user:#{other_user.id}"
        expect(key).not_to match(SpreeExperiments::SubjectResolver::ANON_ID_FORMAT)
      end

      it "gives the second user their own key once they have one" do
        described_class.identify!(anon_id: 'their-phone', user: other_user)
        expect(described_class.resolve(anon_id: 'device', user: other_user)).to eq 'their-phone'
      end

      it 'leaves the first user and anonymous requests on the first key' do
        expect(described_class.resolve(anon_id: 'device', user: user)).to eq 'device'
        expect(described_class.resolve(anon_id: 'device')).to eq 'device'
      end

      it "carries the per-user key's assignments over when the second user identifies elsewhere" do
        experiment
        synthetic = described_class.resolve(anon_id: 'device', user: other_user)
        before = assign(synthetic)['exp']
        Spree::Assignment.create!(experiment: Spree::Experiment.find_by!(key: 'exp'), subject_key: 'laptop',
                                  variant_key: before == 'control' ? 'treatment' : 'control')

        expect(described_class.identify!(anon_id: 'laptop', user: other_user)).to eq synthetic
        expect(Spree::SubjectAlias.find_by!(anon_id: 'laptop').subject_key).to eq synthetic
        expect(Spree::Assignment.where(subject_key: 'laptop')).to be_empty
        expect(assign(described_class.resolve(anon_id: 'laptop', user: other_user))['exp']).to eq before
        expect(assign(described_class.resolve(anon_id: 'laptop'))['exp']).to eq before
      end

      it 'links a first anon ID normally when the per-user key holds nothing' do
        expect(described_class.identify!(anon_id: 'laptop', user: other_user)).to eq 'laptop'
      end
    end

    it "resolves a known anon ID to its alias's key" do
      described_class.identify!(anon_id: 'anon-1', user: user)
      described_class.identify!(anon_id: 'anon-2', user: user)
      expect(described_class.resolve(anon_id: 'anon-2')).to eq 'anon-1'
    end
  end

  describe '.identify!' do
    it 'makes the first anon ID linked to a user their key' do
      expect(described_class.identify!(anon_id: 'anon-1', user: user)).to eq 'anon-1'
      row = Spree::SubjectAlias.find_by!(anon_id: 'anon-1')
      expect([row.subject_key, row.user_id]).to eq ['anon-1', user.id]
    end

    it 'keeps an anonymous subject on its variant after identify!' do
      exp = experiment
      before = assign('anon-1')['exp']
      key = described_class.identify!(anon_id: 'anon-1', user: user)
      expect(key).to eq 'anon-1'
      expect(assign(described_class.resolve(anon_id: 'anon-1', user: user))['exp']).to eq before
      expect(exp.assignments.count).to eq 1
    end

    it "resolves a second device's anon ID to the user's key" do
      described_class.identify!(anon_id: 'phone', user: user)
      expect(described_class.identify!(anon_id: 'laptop', user: user)).to eq 'phone'
      expect(Spree::SubjectAlias.find_by!(anon_id: 'laptop').subject_key).to eq 'phone'
      expect(described_class.resolve(anon_id: 'laptop')).to eq 'phone'
      expect(described_class.resolve(anon_id: 'laptop', user: user)).to eq 'phone'
    end

    it "discards the later anon ID's assignments and tags so the user's key wins" do
      exp = experiment
      assign('phone')
      Spree::Assignment.create!(experiment: exp, subject_key: 'laptop', variant_key: 'treatment')
      Spree::SubjectTag.create!(subject_key: 'laptop', tag: 'lawyer')
      described_class.identify!(anon_id: 'phone', user: user)
      described_class.identify!(anon_id: 'laptop', user: user)

      expect(Spree::Assignment.where(subject_key: 'laptop')).to be_empty
      expect(Spree::SubjectTag.where(subject_key: 'laptop')).to be_empty
      expect(Spree::Assignment.where(subject_key: 'phone').count).to eq 1
    end

    it 'raises AliasConflict when the anon ID is linked to a different user' do
      described_class.identify!(anon_id: 'anon-1', user: user)
      expect { described_class.identify!(anon_id: 'anon-1', user: other_user) }
        .to raise_error(SpreeExperiments::AliasConflict)
      expect(Spree::SubjectAlias.find_by!(anon_id: 'anon-1').user_id).to eq user.id
    end

    it 'is a no-op when the same pair is identified again' do
      described_class.identify!(anon_id: 'anon-1', user: user)
      expect { expect(described_class.identify!(anon_id: 'anon-1', user: user)).to eq 'anon-1' }
        .not_to(change { Spree::SubjectAlias.pluck(:id, :subject_key, :user_id, :updated_at) })
    end
  end
end
