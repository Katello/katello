import React from 'react';
import { render } from '@testing-library/react';
import ContentCounts from '../ContentCounts';

// Container labels come from ContentCounts, not the generic content registry.
jest.mock('../../../../Content/ContentConfig', () => []);

const legacy = { docker_manifest: 2, docker_manifest_list: 1, docker_tag: 5 };
const current = { container_manifest: 2, container_manifest_list: 1, container_tag: 5 };

it.each([
  ['Docker keys', legacy],
  ['Container keys', current],
  ['both names', { ...current, ...legacy }],
])('renders each count once with %s', (_, counts) => {
  const view = render(<ContentCounts productId={1} repoId={2} counts={counts} />);
  expect(view.getAllByRole('link')).toHaveLength(3);
  expect(view.getByText('2 container manifests')).toBeInTheDocument();
  expect(view.getByText('1 container manifest list')).toBeInTheDocument();
  expect(view.getByText('5 container tags')).toBeInTheDocument();
});
